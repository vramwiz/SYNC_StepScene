unit StepScene_Lighting;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 一日の色と点灯量を補間し、灯りが各メッシュ頂点に届く量を求める。

interface

uses System.Generics.Collections, StepScene_Mesh, StepScene_Settings;

type
  TSceneLamp = record
    Position: TVec3;
    Radius, InvRadiusSquared, Strength: Single;
  end;
  TSceneLamps = TList<TSceneLamp>;
  TSceneLighting = record
    SkyTop, SkyBottom: Cardinal;
    SkySpan, LampLevel: Single;
    Neutral: Boolean;
    Red, Green, Blue: array[Byte] of Cardinal;
    function Grade(Color: Cardinal): Cardinal; inline;
  end;

// Hour は 0～24 時。評価結果はフレームに属し、形状のキャッシュは更新しない。
// 0 時と 24 時は同じ空の色と点灯量を返す。
procedure EvaluateLighting(SceneType: TSceneType; Hour: Double; SkyColor: Cardinal;
  out Lighting: TSceneLighting);
// メートル単位の位置と半径を呼出側の一覧に追加する。光源一覧の所有権は変わらない。
procedure AddSceneLamp(Lamps: TSceneLamps; const Position: TVec3; Radius, Strength: Single);
// MinZ～MaxZ は区画の範囲。該当する光源の受光量を Mesh の頂点に保存する。
// 時刻による点灯量は描画時に掛けるため、照明の切り替えで形状を作り直さない。
procedure BakeLampLight(var Mesh: TSceneMesh; Lamps: TSceneLamps; MinZ, MaxZ: Single);

implementation

uses System.Math;

type
  TLightingKey = record
    Hour: Double;
    R, G, B: Single;
    Top, Bottom: Cardinal;
    SkyMix, LampLevel: Single;
  end;

const
  LightingKeys: array[0..10] of TLightingKey = (
    (Hour:0;    R:0.105; G:0.130; B:0.185; Top:$070D19; Bottom:$121D2E; SkyMix:0.97; LampLevel:0.88),
    (Hour:4.5;  R:0.118; G:0.149; B:0.215; Top:$0A1223; Bottom:$1A283D; SkyMix:0.95; LampLevel:0.88),
    (Hour:5.6;  R:0.345; G:0.405; B:0.515; Top:$35466B; Bottom:$C69286; SkyMix:0.88; LampLevel:0.57),
    (Hour:6.7;  R:0.825; G:0.765; B:0.750; Top:$7791AF; Bottom:$FBD4AA; SkyMix:0.69; LampLevel:0.05),
    (Hour:9;    R:1.000; G:1.000; B:1.000; Top:$000000; Bottom:$000000; SkyMix:0.00; LampLevel:0.00),
    (Hour:14.5; R:1.000; G:1.000; B:1.000; Top:$000000; Bottom:$000000; SkyMix:0.00; LampLevel:0.00),
    (Hour:16.2; R:1.015; G:0.935; B:0.840; Top:$8D9BB5; Bottom:$F5D7AF; SkyMix:0.34; LampLevel:0.00),
    (Hour:17.7; R:0.895; G:0.710; B:0.550; Top:$68718E; Bottom:$F6A980; SkyMix:0.86; LampLevel:0.16),
    (Hour:18.8; R:0.525; G:0.405; B:0.470; Top:$333758; Bottom:$CB826F; SkyMix:0.94; LampLevel:0.63),
    (Hour:20.1; R:0.220; G:0.235; B:0.340; Top:$15213E; Bottom:$6E5062; SkyMix:0.94; LampLevel:0.88),
    (Hour:24;   R:0.105; G:0.130; B:0.185; Top:$070D19; Bottom:$121D2E; SkyMix:0.97; LampLevel:0.88));

  IndoorLightingKeys: array[0..9] of TLightingKey = (
    (Hour:0;    R:0.048; G:0.058; B:0.088; Top:$070A12; Bottom:$101722; SkyMix:0.99; LampLevel:0.00),
    (Hour:4.5;  R:0.048; G:0.058; B:0.088; Top:$070A12; Bottom:$101722; SkyMix:0.99; LampLevel:0.00),
    (Hour:5.8;  R:0.275; G:0.301; B:0.400; Top:$38455F; Bottom:$776F77; SkyMix:0.88; LampLevel:0.54),
    (Hour:9;    R:1.000; G:1.000; B:1.000; Top:$000000; Bottom:$000000; SkyMix:0.00; LampLevel:0.00),
    (Hour:15.5; R:1.000; G:1.000; B:1.000; Top:$000000; Bottom:$000000; SkyMix:0.00; LampLevel:0.00),
    (Hour:18.1; R:0.610; G:0.525; B:0.480; Top:$464554; Bottom:$A77E68; SkyMix:0.81; LampLevel:0.56),
    (Hour:20;   R:0.155; G:0.172; B:0.219; Top:$151C2B; Bottom:$2C303A; SkyMix:0.94; LampLevel:0.92),
    (Hour:22;   R:0.115; G:0.129; B:0.172; Top:$0C1424; Bottom:$1A2130; SkyMix:0.97; LampLevel:0.92),
    (Hour:23.5; R:0.048; G:0.058; B:0.088; Top:$070A12; Bottom:$101722; SkyMix:0.99; LampLevel:0.00),
    (Hour:24;   R:0.048; G:0.058; B:0.088; Top:$070A12; Bottom:$101722; SkyMix:0.99; LampLevel:0.00));

function TSceneLighting.Grade(Color: Cardinal): Cardinal;
begin
  if Neutral then Exit(Color);
  Result := Red[Color shr 16] or Green[(Color shr 8) and $FF] or Blue[Color and $FF];
end;

procedure EvaluateKeys(const Keys: array of TLightingKey; Hour: Double; DayTop, DayBottom: Cardinal;
  out Lighting: TSceneLighting);
var
  A, B: ^TLightingKey;
  Interval, I: Integer;
  T, R, G, Bl: Double;
begin
  Interval := 0;
  while (Interval < High(Keys)-1) and (Hour > Keys[Interval+1].Hour) do
    Inc(Interval);
  A := @Keys[Interval];
  B := @Keys[Interval+1];
  T := EnsureRange((Hour-A^.Hour)/(B^.Hour-A^.Hour),0.0,1.0);
  T := T*T*(3-2*T);

  R := A^.R+(B^.R-A^.R)*T;
  G := A^.G+(B^.G-A^.G)*T;
  Bl := A^.B+(B^.B-A^.B)*T;
  Lighting.Neutral := (R = 1) and (G = 1) and (Bl = 1);
  if not Lighting.Neutral then
    for I := 0 to 255 do
    begin
      Lighting.Red[I] := Cardinal(Min(255,Round(I*R))) shl 16;
      Lighting.Green[I] := Cardinal(Min(255,Round(I*G))) shl 8;
      Lighting.Blue[I] := Min(255,Round(I*Bl));
    end;

  Lighting.SkyTop := MixColor(MixColor(DayTop,A^.Top,A^.SkyMix),
    MixColor(DayTop,B^.Top,B^.SkyMix),T);
  Lighting.SkyBottom := MixColor(MixColor(DayBottom,A^.Bottom,A^.SkyMix),
    MixColor(DayBottom,B^.Bottom,B^.SkyMix),T);
  // 薄明の地平線色を地形の上にも残す。昼は元の空の勾配を使う。
  Lighting.SkySpan := 1-0.48*(A^.SkyMix+(B^.SkyMix-A^.SkyMix)*T);
  Lighting.LampLevel := A^.LampLevel+(B^.LampLevel-A^.LampLevel)*T;
end;

procedure EvaluateLighting(SceneType: TSceneType; Hour: Double; SkyColor: Cardinal;
  out Lighting: TSceneLighting);
var
  DayTop, DayBottom: Cardinal;
begin
  DayTop := Shade(SkyColor,0.86);
  DayBottom := MixColor(SkyColor,$F1F2E8,0.53);
  if (SceneType = stNeighborhood) and (SkyColor = DefaultSky) then
  begin
    DayTop := $3D81C5;
    DayBottom := $ADD7F3;
  end;

  if SceneType in [stHouse,stSchool] then
    EvaluateKeys(IndoorLightingKeys,Hour,DayTop,DayBottom,Lighting)
  else
    EvaluateKeys(LightingKeys,Hour,DayTop,DayBottom,Lighting);
end;

procedure AddSceneLamp(Lamps: TSceneLamps; const Position: TVec3; Radius, Strength: Single);
var
  Lamp: TSceneLamp;
begin
  if Lamps = nil then Exit;
  Lamp.Position := Position;
  Lamp.Radius := Radius;
  Lamp.InvRadiusSquared := 1/Sqr(Radius);
  Lamp.Strength := Strength;
  Lamps.Add(Lamp);
end;

procedure BakeLampLight(var Mesh: TSceneMesh; Lamps: TSceneLamps; MinZ, MaxZ: Single);
var
  Nearby: TArray<TSceneLamp>;
  Lamp: TSceneLamp;
  Count, I, J, K: Integer;
  V: TVec3;
  Weight, Gain: Single;
begin
  if (Lamps = nil) or (Lamps.Count = 0) or (Length(Mesh) = 0) then Exit;
  Count := 0;
  SetLength(Nearby,Lamps.Count);
  for Lamp in Lamps do
    if (Lamp.Position.Z+Lamp.Radius >= MinZ) and (Lamp.Position.Z-Lamp.Radius <= MaxZ) then
    begin
      Nearby[Count] := Lamp;
      Inc(Count);
    end;
  if Count = 0 then Exit;

  for I := 0 to High(Mesh) do
    if Mesh[I].Emission = 0 then
      for J := 0 to 2 do
      begin
        Gain := 0;
        for K := 0 to Count-1 do
        begin
          V := Subtract(Mesh[I].Vertices[J],Nearby[K].Position);
          // 笠や庇の上に漏れる光を抑え、明るさを足元に残す。
          Weight := 1-(Dot(V,V)+0.8*Sqr(Max(0,V.Y)))*Nearby[K].InvRadiusSquared;
          if Weight > 0 then Gain := Gain+Sqr(Weight)*Nearby[K].Strength;
        end;
        Mesh[I].LampLight[J] := Min(255,Round(255*Gain));
      end;
end;

end.

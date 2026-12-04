unit StepScene_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 内蔵透視カメラで三角形を投影し、ピクセル単位の深度で前後関係を解決する。

{$POINTERMATH ON}

interface

uses System.Math, AviUtl2FilterTypes, StepScene_Settings, StepScene_Mesh,
  StepScene_World, StepScene_Lighting, Motion_Gaze;

type
  TCameraVertex = record
    Position: TVec3;
    Illumination: Single;
  end;

  TSceneRenderer = class
  private
    FMeshValid: Boolean;
    FFrameValid, FLastSky: Boolean;
    FLastSkyColor: Cardinal;
    FLastHour: Double;
    FLighting: TSceneLighting;
    FLastPose: TStepPose;
    FLastGaze: TGazeOffset;
    // 形状用の設定を保持し、視線や時刻だけが変わる間はワールドを再利用する。
    FWorldSettings: TWorldSettings;
    FWorld: TStepWorld;
    FImage: TArray<Cardinal>;
    FDepth: TArray<Single>;
    FWidth, FHeight: Integer;
    FEye, FForward, FRight, FUp: TVec3;
    FFocal, FCenterX, FCenterY: Double;
    procedure Clear(Sky: Boolean);
    procedure SetCamera(const Pose: TStepPose; const Gaze: TGazeOffset);
    procedure DrawMesh(const Mesh: TSceneMesh);
    procedure DrawTriangle(const Face: TSceneTriangle);
    procedure Rasterize(const A, B, C: TCameraVertex; Color: Cardinal);
  public
    // ピクセル寸法とカメラ姿勢を指定する。寸法が範囲外なら nil を返す。
    // RGBA バッファはレンダラーが所有し、次の Render または解放まで有効。
    function Render(Width, Height: Integer; const Settings: TStepSettings;
      const Pose: TStepPose): PPIXEL_RGBA;
  end;

const
  MaxDimension = 8192;
  MaxPixels = 16777216;

implementation

const
  NearPlane: Single = 0.085;

type
  TProjectedPoint = record
    X, Y, InvZ, LightZ: Double;
  end;

function PixelBound(Position: Double; Limit: Integer): Integer; inline;
begin
  if Position <= 0.5 then Exit(0);
  if Position >= Limit+0.5 then Exit(Limit);
  Result := Trunc(Position-0.5);
  if Result+0.5 < Position then Inc(Result);
end;

function OpaqueRGBA(Color: Cardinal): Cardinal;
begin
  Result := $FF000000 or ((Color and $FF) shl 16) or (Color and $FF00) or (Color shr 16);
end;

function ApplyLampLight(Color: Cardinal; Strength: Integer): Cardinal; inline;
var
  R, G, B: Cardinal;
begin
  Strength := EnsureRange(Strength,0,255);
  R := Min(255,Integer(Color and $FF)+((125*Strength+128) shr 8));
  G := Min(255,Integer((Color shr 8) and $FF)+((84*Strength+128) shr 8));
  B := Min(255,Integer((Color shr 16) and $FF)+((46*Strength+128) shr 8));
  Result := $FF000000 or R or (G shl 8) or (B shl 16);
end;

procedure TSceneRenderer.Clear(Sky: Boolean);
var
  Y, X: Integer;
  C: Cardinal;
  SkyRows: Double;
  Row: PCardinal;
begin
  FillChar(FDepth[0], Length(FDepth)*SizeOf(Single), 0);
  if not Sky then
  begin
    FillChar(FImage[0], Length(FImage)*SizeOf(Cardinal), 0);
    Exit;
  end;
  SkyRows := Max(1,FHeight-1)*Double(FLighting.SkySpan);
  Row := @FImage[0];
  for Y := 0 to FHeight-1 do
  begin
    C := OpaqueRGBA(MixColor(FLighting.SkyTop,FLighting.SkyBottom,Min(1,Y/SkyRows)));
    for X := 0 to FWidth-1 do Row[X] := C;
    Inc(Row,FWidth);
  end;
end;

procedure TSceneRenderer.SetCamera(const Pose: TStepPose; const Gaze: TGazeOffset);
var
  Pitch, Yaw, SP, CP, SY, CY, FX, FZ: Double;
  YawForward: TVec3;
begin
  FCenterX := FWidth*0.5;
  FCenterY := FHeight*0.5;
  // 標準画角は縦 58 度。縦長画面では横の画角も確保する。
  FFocal := Min(FHeight*0.902, FWidth*1.18);
  Pitch := ArcTan(Pose.VanishingY*FHeight/(100*FFocal));
  SinCos(Pitch,SP,CP);
  Yaw := ArcTan(-Pose.VanishingX*FWidth*CP/(100*FFocal));
  if Gaze.Pitch <> 0 then
    SinCos(EnsureRange(Pitch+DegToRad(Gaze.Pitch),-Pi/2,Pi/2),SP,CP);
  SinCos(Yaw+DegToRad(Gaze.Yaw),SY,CY);
  FX := Pose.ForwardX*CY+Pose.ForwardZ*SY;
  FZ := Pose.ForwardZ*CY-Pose.ForwardX*SY;
  YawForward := Vec(FX,0,FZ);
  FRight := Vec(FZ,0,-FX);
  FForward := Add(Scale(YawForward,CP),Vec(0,SP,0));
  FUp := Add(Scale(YawForward,-SP),Vec(0,CP,0));
  FEye := Vec(Pose.X,Pose.Y,Pose.Z);
end;

procedure TSceneRenderer.Rasterize(const A, B, C: TCameraVertex; Color: Cardinal);
var
  P0, P1, P2, Swap: TProjectedPoint;
  Area, DepthDX, DepthDY, LightDX, LightDY, LongSlope: Double;
  MidOnLeft, Lit: Boolean;

  function Project(const P: TCameraVertex): TProjectedPoint;
  begin
    Result.InvZ := 1.0/P.Position.Z;
    Result.X := FCenterX + FFocal*P.Position.X*Result.InvZ;
    Result.Y := FCenterY - FFocal*P.Position.Y*Result.InvZ;
    Result.LightZ := P.Illumination*Result.InvZ;
  end;

  procedure DrawSpans(const First, Last: TProjectedPoint);
  var
    Y, X, L, R, Row, StartY, EndY: Integer;
    ShortSlope, LongX, ShortX: Double;
    Z, DZ, LightZ, DeltaLight: Single;
    Depth: PSingle;
    Pixels: PCardinal;
  begin
    if Last.Y-First.Y <= 1E-9 then Exit;
    StartY := PixelBound(First.Y,FHeight);
    EndY := PixelBound(Last.Y,FHeight);
    if StartY >= EndY then Exit;
    ShortSlope := (Last.X-First.X)/(Last.Y-First.Y);
    LongX := P0.X+(StartY+0.5-P0.Y)*LongSlope;
    ShortX := First.X+(StartY+0.5-First.Y)*ShortSlope;
    Row := StartY*FWidth;
    DZ := DepthDX;
    for Y := StartY to EndY-1 do
    begin
      if MidOnLeft then
      begin
        L := PixelBound(ShortX,FWidth);
        R := PixelBound(LongX,FWidth);
      end else
      begin
        L := PixelBound(LongX,FWidth);
        R := PixelBound(ShortX,FWidth);
      end;
      if L < R then
      begin
        Z := P0.InvZ+(L+0.5-P0.X)*DepthDX+(Y+0.5-P0.Y)*DepthDY;
        Depth := @FDepth[Row+L];
        Pixels := @FImage[Row+L];
        if Lit then
        begin
          LightZ := P0.LightZ+(L+0.5-P0.X)*LightDX+(Y+0.5-P0.Y)*LightDY;
          DeltaLight := LightDX;
          for X := L to R-1 do
          begin
            if Z > Depth^ then
            begin
              Depth^ := Z;
              Pixels^ := ApplyLampLight(Color,Round(LightZ/Z));
            end;
            Inc(Depth);
            Inc(Pixels);
            LightZ := LightZ+DeltaLight;
            Z := Z+DZ;
          end;
        end else
          for X := L to R-1 do
          begin
            if Z > Depth^ then
            begin
              Depth^ := Z;
              Pixels^ := Color;
            end;
            Inc(Depth);
            Inc(Pixels);
            Z := Z+DZ;
          end;
      end;
      LongX := LongX+LongSlope;
      ShortX := ShortX+ShortSlope;
      Inc(Row,FWidth);
    end;
  end;

begin
  P0 := Project(A);
  P1 := Project(B);
  P2 := Project(C);
  if (Max(P0.X,Max(P1.X,P2.X)) < 0.5) or
    (Min(P0.X,Min(P1.X,P2.X)) > FWidth-0.5) then Exit;
  if P0.Y > P1.Y then begin Swap := P0; P0 := P1; P1 := Swap; end;
  if P1.Y > P2.Y then begin Swap := P1; P1 := P2; P2 := Swap; end;
  if P0.Y > P1.Y then begin Swap := P0; P0 := P1; P1 := Swap; end;
  if (P0.Y > FHeight-0.5) or (P2.Y < 0.5) or (P2.Y-P0.Y <= 1E-9) then Exit;

  Area := (P1.X-P0.X)*(P2.Y-P0.Y)-(P2.X-P0.X)*(P1.Y-P0.Y);
  if Abs(Area) < 1E-6 then Exit;
  // 逆深度は画面空間で線形になる。水平スパンごとに一度だけ初期値を求める。
  DepthDX := ((P1.InvZ-P0.InvZ)*(P2.Y-P0.Y)-(P2.InvZ-P0.InvZ)*(P1.Y-P0.Y))/Area;
  DepthDY := ((P1.X-P0.X)*(P2.InvZ-P0.InvZ)-(P2.X-P0.X)*(P1.InvZ-P0.InvZ))/Area;
  Lit := (P0.LightZ > 0) or (P1.LightZ > 0) or (P2.LightZ > 0);
  LightDX := 0;
  LightDY := 0;
  if Lit then
  begin
    // 受光量も逆深度で補正し、近い石段で点灯の境目が伸びないようにする。
    LightDX := ((P1.LightZ-P0.LightZ)*(P2.Y-P0.Y)-(P2.LightZ-P0.LightZ)*(P1.Y-P0.Y))/Area;
    LightDY := ((P1.X-P0.X)*(P2.LightZ-P0.LightZ)-(P2.X-P0.X)*(P1.LightZ-P0.LightZ))/Area;
  end;
  LongSlope := (P2.X-P0.X)/(P2.Y-P0.Y);
  MidOnLeft := Area < 0;
  DrawSpans(P0,P1);
  DrawSpans(P1,P2);
end;

procedure TSceneRenderer.DrawTriangle(const Face: TSceneTriangle);
var
  Camera: array[0..2] of TCameraVertex;
  Clipped: array[0..3] of TCameraVertex;
  A, B, Hit: TCameraVertex;
  World: TVec3;
  I, Count, Behind: Integer;
  T, Mist, Haze, LampLevel: Double;
  Color: Cardinal;
begin
  if Face.CullBack and (Dot(Cross(Subtract(Face.Vertices[1],Face.Vertices[0]),
    Subtract(Face.Vertices[2],Face.Vertices[0])),Subtract(FEye,Face.Vertices[0])) <= 0) then Exit;
  Behind := 0;
  for I := 0 to 2 do
  begin
    World := Subtract(Face.Vertices[I],FEye);
    Camera[I].Position := Vec(Dot(World,FRight),Dot(World,FUp),Dot(World,FForward));
    if Camera[I].Position.Z < NearPlane then Inc(Behind);
  end;
  if Behind = 3 then Exit;
  Mist := (Camera[0].Position.Z+Camera[1].Position.Z+Camera[2].Position.Z)/3;
  Haze := EnsureRange((Mist-8)*0.005,0.0,0.22);
  LampLevel := FLighting.LampLevel*(1-Haze);
  Color := Face.Color;
  if Haze > 0 then Color := MixColor(Color,$A6B5AF,Haze);
  Color := FLighting.Grade(Color);
  if (Face.Emission <> 0) and (LampLevel > 0) then
    Color := MixColor(Color,$FFE2AB,LampLevel*Face.Emission/255);
  Color := OpaqueRGBA(Color);
  for I := 0 to 2 do Camera[I].Illumination := Face.LampLight[I]*LampLevel;
  if Behind = 0 then
  begin
    Rasterize(Camera[0],Camera[1],Camera[2],Color);
    Exit;
  end;

  Count := 0;
  A := Camera[2];
  for B in Camera do
  begin
    if (A.Position.Z < NearPlane) <> (B.Position.Z < NearPlane) then
    begin
      T := (NearPlane-A.Position.Z)/(B.Position.Z-A.Position.Z);
      Hit.Position := Vec(A.Position.X+(B.Position.X-A.Position.X)*T,
        A.Position.Y+(B.Position.Y-A.Position.Y)*T,NearPlane);
      Hit.Illumination := A.Illumination+(B.Illumination-A.Illumination)*T;
      Clipped[Count] := Hit;
      Inc(Count);
    end;
    if B.Position.Z >= NearPlane then
    begin
      Clipped[Count] := B;
      Inc(Count);
    end;
    A := B;
  end;
  for I := 1 to Count-2 do
    Rasterize(Clipped[0],Clipped[I],Clipped[I+1],Color);
end;

procedure TSceneRenderer.DrawMesh(const Mesh: TSceneMesh);
var
  I: Integer;
begin
  for I := 0 to High(Mesh) do DrawTriangle(Mesh[I]);
end;

function TSceneRenderer.Render(Width, Height: Integer; const Settings: TStepSettings;
  const Pose: TStepPose): PPIXEL_RGBA;
var
  I: Integer;
  MinZ, MaxZ: Double;
begin
  Result := nil;
  if (Width <= 0) or (Height <= 0) or (Width > MaxDimension) or
    (Height > MaxDimension) or (Int64(Width)*Height > MaxPixels) then Exit;
  if not FMeshValid or not FWorldSettings.SameAs(Settings.World) then
  begin
    FFrameValid := False;
    FWorld := BuildWorld(Settings.World);
    FWorldSettings := Settings.World;
    FMeshValid := True;
  end;
  if FFrameValid and (Width = FWidth) and (Height = FHeight) and
    (FLastSky = Settings.Sky) and (FLastSkyColor = Settings.SkyColor) and
    (FLastHour = Settings.Hour) and
    (FLastGaze.Yaw = Settings.Gaze.Yaw) and (FLastGaze.Pitch = Settings.Gaze.Pitch) and
    (FLastPose.X = Pose.X) and (FLastPose.Y = Pose.Y) and (FLastPose.Z = Pose.Z) and
    (FLastPose.ForwardX = Pose.ForwardX) and (FLastPose.ForwardZ = Pose.ForwardZ) and
    (FLastPose.VanishingX = Pose.VanishingX) and (FLastPose.VanishingY = Pose.VanishingY) then
    Exit(PPIXEL_RGBA(@FImage[0]));
  FFrameValid := False;
  FWidth := Width;
  FHeight := Height;
  SetLength(FImage,FWidth*FHeight);
  SetLength(FDepth,FWidth*FHeight);
  EvaluateLighting(Settings.World.SceneType,Settings.Hour,Settings.SkyColor,FLighting);
  Clear(Settings.Sky);
  SetCamera(Pose,Settings.Gaze);
  if Pose.ForwardZ > 0 then
  begin
    MinZ := Pose.Z-36;
    MaxZ := Pose.Z+145;
  end else
  begin
    MinZ := Pose.Z-145;
    MaxZ := Pose.Z+36;
  end;
  for I := 0 to High(FWorld.Chunks) do
    if (FWorld.Chunks[I].MaxZ+4 >= MinZ) and (FWorld.Chunks[I].MinZ-4 <= MaxZ) then
      DrawMesh(FWorld.Chunks[I].Mesh);
  DrawMesh(FWorld.Mountains);
  FLastSky := Settings.Sky;
  FLastSkyColor := Settings.SkyColor;
  FLastHour := Settings.Hour;
  FLastPose := Pose;
  FLastGaze := Settings.Gaze;
  FFrameValid := True;
  Result := PPIXEL_RGBA(@FImage[0]);
end;

end.

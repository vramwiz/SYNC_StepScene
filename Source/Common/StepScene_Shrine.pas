unit StepScene_Shrine;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 神社の石灯籠、狛犬、社殿、鳥居を同じ座標系の立体メッシュとして追加する。

interface

uses StepScene_Mesh, StepScene_Lighting;

procedure AddLantern(var Mesh: TMeshBuilder; X, Y, Z, Size: Single; Color: Cardinal;
  Lamps: TSceneLamps);
procedure AddGuardian(var Mesh: TMeshBuilder; X, Z: Single; Side: Integer; Color: Cardinal);
procedure AddShrine(var Mesh: TMeshBuilder; Elevation, CenterZ: Single; Color: Cardinal;
  Lamps: TSceneLamps);
procedure AddGate(var Mesh: TMeshBuilder; HalfPath, CenterZ: Single; Color: Cardinal);

implementation

uses System.Math;

const
  BothSides: array[0..1] of Integer = (-1, 1);

procedure AddLantern(var Mesh: TMeshBuilder; X, Y, Z, Size: Single; Color: Cardinal;
  Lamps: TSceneLamps);
var
  I, J: Integer;
  PostX, PostZ: Single;

  function P(A, B, C: Single): TVec3;
  begin
    Result := Vec(X + A * Size, Y + B * Size, Z + C * Size);
  end;

begin
  Mesh.Box(P(-0.32, -0.05, -0.32), P(0.32, 0.10, 0.32), Shade(Color, 0.83));
  Mesh.Box(P(-0.25, 0.10, -0.25), P(0.25, 0.19, 0.25), Color);
  Mesh.Tube(P(0, 0.18, 0), P(0, 0.84, 0), 0.14, 0.10, 6, Color);
  Mesh.Box(P(-0.23, 0.83, -0.23), P(0.23, 0.93, 0.23), Color);
  Mesh.Emission := 255;
  Mesh.Box(P(-0.085, 0.94, -0.085), P(0.085, 1.17, 0.085),
    MixColor($C9A270, Color, 0.22));
  Mesh.Emission := 0;
  AddSceneLamp(Lamps,P(0,1.055,0),2.70*Size,0.46);
  for I in BothSides do
    for J in BothSides do
    begin
      PostX := I * 0.177;
      PostZ := J * 0.177;
      Mesh.Box(P(PostX - 0.037, 0.93, PostZ - 0.037),
        P(PostX + 0.037, 1.23, PostZ + 0.037), Color);
    end;
  Mesh.Box(P(-0.28, 1.22, -0.28), P(0.28, 1.26, 0.28), Shade(Color, 0.9));
  Mesh.Tube(P(0, 1.26, 0), P(0, 1.48, 0), 0.39, 0.11, 4, Color);
  Mesh.Ellipsoid(P(0, 1.51, 0), Vec(0.10*Size, 0.12*Size, 0.10*Size), 6, 4, Color);
end;

procedure AddGuardian(var Mesh: TMeshBuilder; X, Z: Single; Side: Integer; Color: Cardinal);
var
  I: Integer;
  Dark, Mane: Cardinal;

  function P(A, B, C: Single): TVec3;
  begin
    // 左右の狛犬は参道の中央へ少し顔を向ける。
    Result := Vec(X + A*0.96 + C*0.28*Side, B, Z + C*0.96 - A*0.28*Side);
  end;

begin
  Dark := Shade(Color, 0.74);
  Mane := Shade(Color, 0.94);
  Mesh.Box(P(-0.46, -0.02, -0.47), P(0.46, 0.14, 0.50), Dark);
  Mesh.Box(P(-0.38, 0.15, -0.38), P(0.38, 0.39, 0.43), Color);
  Mesh.Ellipsoid(P(0, 0.64, 0.10), Vec(0.26, 0.29, 0.33), 8, 5, Color);
  Mesh.Ellipsoid(P(0, 0.84, -0.04), Vec(0.25, 0.33, 0.27), 8, 5, Mane);
  Mesh.Ellipsoid(P(0, 1.03, -0.15), Vec(0.23, 0.21, 0.21), 8, 4, Color);
  Mesh.Ellipsoid(P(0, 0.98, -0.32), Vec(0.16, 0.10, 0.13), 8, 4, Shade(Color, 1.08));
  Mesh.Ellipsoid(P(0, 1.02, -0.42), Vec(0.067, 0.039, 0.043), 6, 4, Dark);
  if Side > 0 then
    Mesh.Ellipsoid(P(0, 0.934, -0.407), Vec(0.092, 0.026, 0.035), 7, 4, Dark);
  for I in BothSides do
  begin
    Mesh.Ellipsoid(P(I*0.15, 1.19, -0.08), Vec(0.08, 0.12, 0.062), 7, 4, Mane);
    Mesh.Ellipsoid(P(I*0.115, 1.06, -0.31), Vec(0.035, 0.025, 0.021), 6, 4, Dark);
    Mesh.Tube(P(I*0.15, 0.44, -0.19), P(I*0.15, 0.77, -0.14), 0.074, 0.097, 7, Color);
    Mesh.Ellipsoid(P(I*0.15, 0.44, -0.23), Vec(0.094, 0.065, 0.13), 7, 4, Color);
    Mesh.Ellipsoid(P(I*0.17, 0.53, 0.21), Vec(0.14, 0.14, 0.20), 7, 4, Mane);
    Mesh.Ellipsoid(P(I*0.205, 0.95, -0.105), Vec(0.089, 0.128, 0.10), 7, 4, Mane);
  end;
  Mesh.Tube(P(0.08, 0.63, 0.31), P(0.17, 0.83, 0.44), 0.084, 0.094, 7, Color);
  Mesh.Tube(P(0.17, 0.83, 0.44), P(0.09, 1.02, 0.37), 0.094, 0.055, 7, Color);
  Mesh.Ellipsoid(P(0.08, 1.02, 0.35), Vec(0.075, 0.072, 0.09), 7, 4, Color);
end;

procedure AddShrine(var Mesh: TMeshBuilder; Elevation, CenterZ: Single; Color: Cardinal;
  Lamps: TSceneLamps);
const
  RoofHalfWidth = 4.20;
  RidgeZ = 0.98;
  Columns = 44;
  Bands = 15;
var
  Wood, DarkWood, Wall, Roof, Trim, Stone, Rope: Cardinal;
  I, J, Side: Integer;
  A, B, T0, T1, X0, X1, Z0, Y, W: Single;
  P0, P1: TVec3;

  function P(X, Y, Z: Single): TVec3;
  begin
    Result := Vec(X, Elevation + Y, CenterZ + Z);
  end;

  function HeightAt(X, T: Single; S: Integer): Single;
  var
    Eave: Single;
  begin
    Eave := 2.93;
    if S > 0 then Eave := 3.30;
    Result := Eave + (5.62-Eave) * Power(1-T, 2.28) +
      (0.08 + 0.14*T) * Sqr(Sqr(X/RoofHalfWidth));
  end;

  function RoofPoint(X, T: Single; S: Integer; Offset: Single = 0): TVec3;
  var
    Span: Single;
  begin
    if S < 0 then Span := 4.65 else Span := 2.78;
    Result := P(X, HeightAt(X, T, S) + Offset, RidgeZ + S*Span*T);
  end;

begin
  Wood := Color;
  DarkWood := Shade(Wood, 0.64);
  Wall := MixColor(Wood, $C2A67F, 0.31);
  Roof := MixColor($5D686F, Wood, 0.28);
  Trim := Shade(Roof, 1.25);
  Stone := MixColor($A49E90, Wood, 0.27);
  Rope := MixColor($DDC494, Wood, 0.18);
  // 石の基壇、前へ伸びる庇と高床の回廊。
  Mesh.Box(P(-3.61, -0.03, -3.08), P(3.61, 0.17, 3.40), Stone);
  Mesh.Box(P(-3.43, 0.17, -2.87), P(3.43, 0.28, 3.22), Shade(Stone, 1.09));
  Mesh.Box(P(-2.75, 0.24, -1.50), P(2.75, 0.72, 2.70), DarkWood);
  Mesh.Box(P(-3.28, 0.70, -2.03), P(3.28, 0.86, 3.06), Wood);
  for I := 0 to 5 do
    Mesh.Box(P(-1.17, 0.27, -3.38 + I*0.235), P(1.17, 0.37 + I*0.098, -1.98),
      Shade(Wall, 0.91 + 0.025*(I mod 3)));
  for I := -2 to 2 do
    Mesh.Box(P(I*1.34-0.09, 0.27, -1.97), P(I*1.34+0.09, 0.72, -1.77), Wood);
  Mesh.Box(P(-2.83, 0.86, -0.97), P(2.83, 3.10, 2.69), Wall);
  Mesh.Box(P(-2.90, 2.85, -1.05), P(2.90, 3.38, 2.77), DarkWood);
  for I := 0 to 10 do
  begin
    Y := 0.91 + I*0.177;
    Mesh.Box(P(-2.86, Y, -1.00), P(2.86, Y+0.028, 2.72),
      Shade(Wood, 0.85 + 0.043*(I mod 3)));
  end;
  for I := -2 to 2 do
  begin
    X0 := I*1.38;
    Mesh.Box(P(X0-0.084, 0.83, -1.09), P(X0+0.084, 3.35, -0.85), DarkWood);
    Mesh.Box(P(X0-0.084, 0.83, 2.63), P(X0+0.084, 3.42, 2.80), DarkWood);
    Mesh.Box(P(X0-0.13, 2.59, -2.09), P(X0+0.13, 2.80, -1.02), Wood);
  end;
  for Side in BothSides do
  begin
    X0 := Side*3.06;
    // 外周高欄と向拝柱。
    Mesh.Box(P(X0-0.085, 1.09, -1.98), P(X0+0.085, 1.16, 3.03), DarkWood);
    Mesh.Box(P(X0-0.10, 1.28, -1.98), P(X0+0.10, 1.37, 3.03), Wood);
    for I := 0 to 6 do
    begin
      Z0 := -1.95 + I*0.81;
      Mesh.Box(P(X0-0.065, 0.85, Z0-0.065), P(X0+0.065, 1.43, Z0+0.065), Wood);
    end;
    X0 := Side*1.70;
    Mesh.Box(P(X0-0.12, 0.29, -2.55), P(X0+0.12, 2.87, -2.31), Wood);
    Mesh.Box(P(X0-0.24, 0.22, -2.68), P(X0+0.24, 0.32, -2.18), Stone);
    for I := 0 to 2 do
      Mesh.Box(P(X0-0.19-I*0.075, 2.55+I*0.10, -2.64-I*0.075),
        P(X0+0.19+I*0.075, 2.65+I*0.10, -2.20+I*0.08), Wood);
    A := Min(Side*1.17, Side*3.12);
    B := Max(Side*1.17, Side*3.12);
    Mesh.Box(P(A, 1.13, -2.03), P(B, 1.20, -1.91), DarkWood);
    Mesh.Box(P(A, 1.29, -2.04), P(B, 1.38, -1.90), Wood);
    // 正面の提灯と垂れ幕。
    X0 := Side*2.36;
    Mesh.Tube(P(X0, 2.56, -2.10), P(X0, 2.37, -2.10), 0.018, 0.018, 5, DarkWood);
    if Lamps <> nil then Mesh.Emission := 250;
    Mesh.Ellipsoid(P(X0, 2.15, -2.10), Vec(0.19, 0.27, 0.18), 10, 6,
      MixColor($E1BD85, Color, 0.19));
    if Lamps <> nil then Mesh.Emission := 175;
    for J := 0 to 4 do
      Mesh.Tube(P(X0, 1.96+J*0.095, -2.10), P(X0, 1.973+J*0.095, -2.10),
        0.143 + 0.044*Sin(Pi*J/4), 0.143 + 0.044*Sin(Pi*J/4), 10,
        MixColor($BB9B77, Color, 0.29));
    Mesh.Emission := 0;
    AddSceneLamp(Lamps,P(X0,2.15,-2.10),3.65,0.64);
    X0 := Side*1.77;
    Mesh.Quad(P(X0-Side*0.30, 2.49, -1.18), P(X0+Side*0.86, 2.49, -1.16),
      P(X0+Side*0.86, 1.66, -1.18), P(X0-Side*0.12, 1.94, -1.21),
      MixColor($65556C, Color, 0.18), False);
    Mesh.Ellipsoid(P(X0+Side*0.38, 2.14, -1.19), Vec(0.125, 0.11, 0.030),
      10, 4, MixColor($D5CCBC, Color, 0.20));
  end;
  Mesh.Box(P(-2.90, 2.68, -2.58), P(2.90, 2.84, -2.24), DarkWood);
  // 格子戸の奥を暗くし、縦子と框を手前に置く。
  Mesh.Box(P(-1.31, 0.87, -1.05), P(1.31, 2.54, -0.92), Shade(Wood, 0.43));
  Mesh.Box(P(-1.28, 0.89, -1.10), P(1.28, 1.47, -0.99), DarkWood);
  for I := -10 to 10 do
  begin
    X0 := I*0.122;
    Mesh.Box(P(X0-0.021, 1.39, -1.12), P(X0+0.021, 2.51, -1.03), Wood);
  end;
  for I := 0 to 5 do
  begin
    Y := 1.45 + 0.202*I;
    Mesh.Box(P(-1.28, Y, -1.122), P(1.28, Y+0.025, -1.03), Wood);
  end;
  Mesh.Box(P(-0.042, 0.87, -1.15), P(0.042, 2.56, -1.04), Wall);
  Mesh.Box(P(-0.48, 2.48, -2.47), P(0.48, 2.63, -2.35), Wall);
  for I := -3 to 3 do
    Mesh.Box(P(I*0.108-0.031, 2.53, -2.476), P(I*0.108+0.031, 2.55, -2.464), DarkWood);
  // 弛んだしめ縄と折れた紙垂。
  P0 := P(-1.64, 2.65, -2.65);
  for I := 1 to 20 do
  begin
    X0 := -1.64 + I*0.164;
    Y := 2.19 + 0.46*Sqr(X0/1.64);
    P1 := P(X0, Y, -2.65);
    Mesh.Tube(P0, P1, 0.044, 0.044, 7, Rope);
    P0 := P1;
  end;
  for I := -2 to 2 do
  begin
    X0 := I*0.54;
    Y := 2.18 + 0.46*Sqr(X0/1.64);
    for J := 0 to 2 do
    begin
      X1 := X0 + (J mod 2)*0.056;
      Mesh.Quad(P(X1-0.047, Y-J*0.094, -2.679-J*0.025),
        P(X1+0.044, Y-J*0.094, -2.679-J*0.025),
        P(X1+0.010, Y-(J+1)*0.094, -2.714-J*0.025),
        P(X1-0.078, Y-(J+1)*0.094, -2.714-J*0.025),
        MixColor($E3DAC9, Wood, 0.12), False);
    end;
  end;
  // 三面図に合わせ、棟から前へ長く流し、背面は短くする。
  for Side in BothSides do
  begin
    for J := 0 to Bands-1 do
    begin
      T0 := J/Bands;
      T1 := (J+1)/Bands;
      for I := 0 to Columns-1 do
      begin
        X0 := -RoofHalfWidth + 2*RoofHalfWidth*I/Columns;
        X1 := -RoofHalfWidth + 2*RoofHalfWidth*(I+1)/Columns;
        W := 0.013 + 0.008*(J mod 2);
        A := X0 + (X1-X0)*0.53;
        if Side < 0 then
        begin
          Mesh.Quad(RoofPoint(X0,T0,Side), RoofPoint(X0,T1,Side),
            RoofPoint(A,T1,Side,W), RoofPoint(A,T0,Side,W), Shade(Roof,0.91), False);
          Mesh.Quad(RoofPoint(A,T0,Side,W), RoofPoint(A,T1,Side,W),
            RoofPoint(X1,T1,Side), RoofPoint(X1,T0,Side), Shade(Roof,1.06), False);
        end else
          Mesh.Quad(RoofPoint(X0,T0,Side), RoofPoint(X0,T1,Side),
            RoofPoint(X1,T1,Side), RoofPoint(X1,T0,Side), Shade(Roof,0.91), False);
        if (I mod 2 = 0) and (Side < 0) then
          Mesh.Tube(RoofPoint(X0, T1, Side, 0.021),
            RoofPoint(X1+(X1-X0), T1, Side, 0.021), 0.013, 0.013, 4, Trim);
      end;
      // 破風の縁と妻板。屋根の下から見上げる場面にも厚みを残す。
      for I in BothSides do
      begin
        X0 := I*RoofHalfWidth;
        P0 := RoofPoint(X0, T0, Side);
        P1 := RoofPoint(X0, T1, Side);
        Mesh.Quad(P0, P1, Add(P1,Vec(0,-0.13,0)), Add(P0,Vec(0,-0.13,0)), Trim, False);
        if (T0 <= 0.69) then
          Mesh.Quad(P(I*2.81,P0.Y-Elevation-0.14,P0.Z-CenterZ),
            P(I*2.81,P1.Y-Elevation-0.14,P1.Z-CenterZ),
            P(I*2.81,3.07,P1.Z-CenterZ), P(I*2.81,3.07,P0.Z-CenterZ), DarkWood, False);
      end;
      for I := 0 to 15 do
      begin
        X0 := -RoofHalfWidth+RoofHalfWidth*I/8;
        X1 := X0+RoofHalfWidth/8;
        Mesh.Quad(RoofPoint(X0,T0,Side,-0.155),RoofPoint(X1,T0,Side,-0.155),
          RoofPoint(X1,T1,Side,-0.155),RoofPoint(X0,T1,Side,-0.155),DarkWood,False);
      end;
    end;
    for I := 0 to 31 do
    begin
      X0 := -RoofHalfWidth + 2*RoofHalfWidth*I/32;
      X1 := -RoofHalfWidth + 2*RoofHalfWidth*(I+1)/32;
      P0 := RoofPoint(X0, 1, Side);
      P1 := RoofPoint(X1, 1, Side);
      Mesh.Quad(P0, P1, Add(P1,Vec(0,-0.16,0)), Add(P0,Vec(0,-0.16,0)), Trim, False);
      Mesh.Tube(Add(P0,Vec(0,-0.020,0)), Add(P1,Vec(0,-0.020,0)), 0.040, 0.040, 5, Roof);
      Mesh.Box(Add(P0,Vec(-0.025,-0.24,Min(0,-Side*0.13))),
        Add(P0,Vec(0.045,-0.12,Max(0,-Side*0.13))), Wood);
    end;
  end;
  Mesh.Tube(P(-4.15,5.74,RidgeZ), P(4.15,5.74,RidgeZ), 0.12, 0.12, 8, Roof);
  Mesh.Tube(P(-4.18,5.61,RidgeZ), P(4.18,5.61,RidgeZ), 0.16, 0.16, 8, Trim);
  for Side in BothSides do
    Mesh.Ellipsoid(P(Side*4.10,5.72,RidgeZ), Vec(0.145,0.23,0.22), 8, 5, Trim);
end;

procedure AddGate(var Mesh: TMeshBuilder; HalfPath, CenterZ: Single; Color: Cardinal);
var
  Side, I: Integer;
  Pillar, Span, X0, X1: Single;
  Stone, Edge: Cardinal;

  function P(X, Y, Z: Single): TVec3;
  begin
    Result := Vec(X, Y, CenterZ+Z);
  end;

  procedure Crossbeam(Height, Thickness, Depth, Curvature: Single; C: Cardinal);
  var
    I, Side: Integer;
    X0, X1, H0, H1: Single;
  begin
    for I := 0 to 17 do
    begin
      X0 := Span * (I/9-1);
      X1 := Span * ((I+1)/9-1);
      H0 := Height+Curvature*Sqr(Sqr(X0/Span));
      H1 := Height+Curvature*Sqr(Sqr(X1/Span));
      Mesh.Quad(P(X0,H0,-Depth),P(X1,H1,-Depth),P(X1,H1-Thickness,-Depth),
        P(X0,H0-Thickness,-Depth),C);
      Mesh.Quad(P(X1,H1,Depth),P(X0,H0,Depth),P(X0,H0-Thickness,Depth),
        P(X1,H1-Thickness,Depth),C);
      Mesh.Quad(P(X0,H0,-Depth),P(X0,H0,Depth),P(X1,H1,Depth),P(X1,H1,-Depth),C);
      Mesh.Quad(P(X1,H1-Thickness,-Depth),P(X1,H1-Thickness,Depth),
        P(X0,H0-Thickness,Depth),P(X0,H0-Thickness,-Depth),C);
    end;
    for Side in BothSides do
    begin
      X0 := Side*Span;
      H0 := Height+Curvature;
      Mesh.Quad(P(X0,H0,-Depth),P(X0,H0,Depth),P(X0,H0-Thickness,Depth),
        P(X0,H0-Thickness,-Depth),C,False);
    end;
  end;

begin
  Stone := Color;
  Edge := Shade(Stone, 0.88);
  Pillar := HalfPath + 0.31;
  Span := Pillar + 0.75;
  for Side in BothSides do
  begin
    X0 := Side*Pillar;
    X1 := Side*(Pillar-0.105);
    Mesh.Box(P(X0-0.35,-0.035,-0.35), P(X0+0.35,0.15,0.35), Edge);
    Mesh.Tube(P(X0,0.14,0), P(X0,0.29,0), 0.31, 0.238, 16, Stone);
    Mesh.Tube(P(X0,0.23,0), P(X1,3.22,0), 0.224, 0.179, 16, Stone);
  end;
  Mesh.Box(P(-Pillar-0.48,2.47,-0.125), P(Pillar+0.48,2.69,0.125), Stone);
  Crossbeam(3.20, 0.18, 0.183, 0.104, Edge);
  Crossbeam(3.28, 0.095, 0.247, 0.17, Stone);
  Mesh.Box(P(-0.19,2.62,-0.226), P(0.19,3.16,0.19), Edge);
  Mesh.Box(P(-0.14,2.67,-0.242), P(0.14,3.11,-0.218), Shade(Stone, 1.02));
  for I := 0 to 2 do
  begin
    Mesh.Box(P(-0.059,2.745+I*0.114,-0.25), P(0.058,2.772+I*0.114,-0.238), Edge);
    Mesh.Box(P(-0.014,2.718+I*0.114,-0.25), P(0.014,2.80+I*0.114,-0.238), Edge);
  end;
end;

end.

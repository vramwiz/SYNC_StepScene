unit StepScene_House;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 住宅の蹴込み板付き階段と、上下の横廊下をメートル単位で構築する。

interface

uses StepScene_Settings, StepScene_World;

// 1F、階段室、2F のメッシュを返す。光源と頂点の位置は室内で共通。
function BuildHouseWorld(const Settings: TWorldSettings): TStepWorld;

implementation

uses System.Math, StepScene_Mesh, StepScene_Lighting;

const
  RoomHeight = 2.48;
  HallDepth = 4.95;
  WingLength = 3.55;
  Sides: array[0..1] of Integer = (-1,1);
  HouseColors: array[TScenePart] of Cardinal = (
    $BC9670, $8B6950, $996C4B, $E7DED0, $F0E9DB, $F7E8C9,
    $687D4D, $7C9D9D, $876B54, $9A998A, $EBE6DB);

function HouseColor(const Settings: TWorldSettings; Part: TScenePart): Cardinal;
begin
  Result := Settings.Parts[Part].Color;
  if Result = DefaultColors[Part] then Result := HouseColors[Part];
end;

procedure AddFloor(var Mesh: TMeshBuilder; X0, X1, Z0, Z1, Y: Single;
  Seed: Integer; Wood: Cardinal);
var
  Rows, Columns, I, J: Integer;
  A, B, C, D, Offset: Single;
  Board, Joint: Cardinal;
begin
  Rows := Max(1,Ceil((Z1-Z0)/0.235));
  Columns := Max(1,Ceil((X1-X0)/1.13));
  Joint := Shade(Wood,0.79);
  for I := 0 to Rows-1 do
  begin
    A := Z0+(Z1-Z0)*I/Rows;
    B := Z0+(Z1-Z0)*(I+1)/Rows;
    Offset := 0.27*(Random01(Seed,I,44)-0.5);
    C := X0;
    for J := 0 to Columns-1 do
    begin
      D := X1;
      if J < Columns-1 then D := X0+(X1-X0)*(J+1+Offset)/Columns;
      Board := Shade(Wood,0.93+0.12*Random01(Seed,I,J+60));
      Mesh.Quad(Vec(C,Y,A),Vec(C,Y,B),Vec(D,Y,B),Vec(D,Y,A),Board,False);
      Mesh.Quad(Vec(C,Y+0.001,A),Vec(C,Y+0.001,A+0.005),
        Vec(D,Y+0.001,A+0.005),Vec(D,Y+0.001,A),Joint,False);
      if J > 0 then
        Mesh.Quad(Vec(C,Y+0.001,A),Vec(C,Y+0.001,B),
          Vec(C+0.006,Y+0.001,B),Vec(C+0.006,Y+0.001,A),Joint,False);
      C := D;
    end;
  end;
end;

procedure AddCeiling(var Mesh: TMeshBuilder; X0, X1, Z0, Z1, Y0, Y1: Single;
  Color: Cardinal);
var
  I, J, Rows, Columns: Integer;
  A, B, C, D, NearY, FarY: Single;
begin
  Rows := Max(1,Ceil((Z1-Z0)/0.38));
  Columns := Max(1,Ceil((X1-X0)/0.45));
  for I := 0 to Rows-1 do
  begin
    A := Z0+(Z1-Z0)*I/Rows;
    B := Z0+(Z1-Z0)*(I+1)/Rows;
    NearY := Y0+(Y1-Y0)*I/Rows;
    FarY := Y0+(Y1-Y0)*(I+1)/Rows;
    for J := 0 to Columns-1 do
    begin
      C := X0+(X1-X0)*J/Columns;
      D := X0+(X1-X0)*(J+1)/Columns;
      Mesh.Quad(Vec(C,NearY,A),Vec(D,NearY,A),Vec(D,FarY,B),Vec(C,FarY,B),Color,False);
    end;
  end;
end;

procedure AddWall(var Mesh: TMeshBuilder; X0, Z0, X1, Z1, Y0, Y1: Single;
  Paint, Trim: Cardinal);
const
  WallLevels: array[0..6] of Single = (0,0.105,0.51,1.02,1.53,2.03,RoomHeight);
var
  I, J, Columns: Integer;
  T0, T1, A, B, C, D, NearY, FarY: Single;
  Tone: Cardinal;
begin
  Columns := Max(1,Ceil(Hypot(X1-X0,Z1-Z0)/0.40));
  for I := 0 to Columns-1 do
  begin
    T0 := I/Columns;
    T1 := (I+1)/Columns;
    A := X0+(X1-X0)*T0;
    B := Z0+(Z1-Z0)*T0;
    C := X0+(X1-X0)*T1;
    D := Z0+(Z1-Z0)*T1;
    NearY := Y0+(Y1-Y0)*T0;
    FarY := Y0+(Y1-Y0)*T1;
    for J := 0 to High(WallLevels)-1 do
    begin
      Tone := Paint;
      if J = 0 then Tone := Trim;
      Mesh.Quad(Vec(A,NearY+WallLevels[J],B),Vec(C,FarY+WallLevels[J],D),
        Vec(C,FarY+WallLevels[J+1],D),Vec(A,NearY+WallLevels[J+1],B),Tone,False);
    end;
  end;
end;

procedure AddSconce(var Mesh: TMeshBuilder; Lamps: TSceneLamps; const Center, Facing: TVec3;
  CaseColor, GlassColor: Cardinal);
var
  Across: TVec3;

  function P(X,Y,D: Single): TVec3;
  begin
    Result := Add(Center,Add(Scale(Across,X),Vec(Facing.X*D,Y,Facing.Z*D)));
  end;

begin
  Across := Cross(Vec(0,1,0),Facing);
  Mesh.Quad(P(-0.135,-0.097,0.013),P(0.135,-0.097,0.013),
    P(0.135,0.097,0.013),P(-0.135,0.097,0.013),CaseColor,False);
  Mesh.Emission := 238;
  Mesh.Quad(P(-0.114,-0.072,0.078),P(0.114,-0.072,0.078),
    P(0.114,0.071,0.078),P(-0.114,0.071,0.078),GlassColor,False);
  Mesh.Emission := 178;
  Mesh.Quad(P(-0.114,-0.072,0.0),P(-0.114,-0.072,0.078),
    P(-0.114,0.071,0.078),P(-0.114,0.071,0.0),GlassColor,False);
  Mesh.Quad(P(0.114,-0.072,0.078),P(0.114,-0.072,0.0),
    P(0.114,0.071,0.0),P(0.114,0.071,0.078),GlassColor,False);
  Mesh.Quad(P(-0.114,-0.072,0.0),P(0.114,-0.072,0.0),
    P(0.114,-0.072,0.078),P(-0.114,-0.072,0.078),GlassColor,False);
  Mesh.Emission := 0;
  AddSceneLamp(Lamps,P(0,-0.20,0.39),3.3,1.02);
end;

procedure AddFlight(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  EndZ, Top: Single; Lamps: TSceneLamps);
var
  I, J, Side, Count: Integer;
  A, B, X0, X1, Z, Y, Rise, Half, RailX, SkirtX: Single;
  Tread, Riser, Rail, Wall, Base, Tone: Cardinal;
begin
  Half := Settings.Width/2;
  Tread := HouseColor(Settings,spGround);
  Wall := HouseColor(Settings,spSideWall);
  Riser := MixColor(Tread,$F8F0E4,0.76);
  Base := HouseColor(Settings,spFoundation);
  Rail := HouseColor(Settings,spRail);
  if Settings.Parts[spGround].Enabled then
    for I := 0 to Settings.Steps-1 do
    begin
      A := I*StepDepth;
      B := (I+1)*StepDepth;
      Y := (I+1)*StepRise;
      Tone := Shade(Tread,0.95+0.10*Random01(Settings.Seed,I,42));
      for J := 0 to 3 do
      begin
        X0 := -Half+Settings.Width*J/4;
        X1 := -Half+Settings.Width*(J+1)/4;
        // 踏み板と蹴込み板はつながり、下側へ抜ける隙間は作らない。
        Mesh.Quad(Vec(X0,Y,A-0.021),Vec(X0,Y,B),Vec(X1,Y,B),Vec(X1,Y,A-0.021),
          Tone,False);
        Mesh.Quad(Vec(X0,Y-StepRise,A),Vec(X0,Y-0.025,A),Vec(X1,Y-0.025,A),
          Vec(X1,Y-StepRise,A),Shade(Riser,0.83),False);
        Mesh.Quad(Vec(X0,Y-0.025,A-0.021),Vec(X0,Y,A-0.021),Vec(X1,Y,A-0.021),
          Vec(X1,Y-0.025,A-0.021),Shade(Tone,0.84),False);
        Mesh.Quad(Vec(X0,Y-0.025,A),Vec(X0,Y-0.025,A-0.021),Vec(X1,Y-0.025,A-0.021),
          Vec(X1,Y-0.025,A),Shade(Tone,0.70),False);
      end;
      Z := A+StepDepth*(0.38+0.24*Random01(Settings.Seed,I,49));
      X0 := -Half*(0.60+0.24*Random01(Settings.Seed,I,51));
      X1 := Half*(0.58+0.26*Random01(Settings.Seed,I,54));
      Mesh.Triangle(Vec(X0,Y+0.001,Z),Vec(X1,Y+0.001,Z+0.005),
        Vec(X0+0.16*Settings.Width,Y+0.001,Z+0.009),Shade(Tone,0.95),False);
    end;
  for Side in Sides do
  begin
    if Settings.Parts[spSideWall].Enabled then
      AddWall(Mesh,Side*Half,0,Side*Half,EndZ,0,Top,
        Shade(Wall,0.90+0.045*Ord(Side<0)),Base);
    if Settings.Parts[spFoundation].Enabled then
    begin
      SkirtX := Side*(Half-0.020);
      for I := 0 to Settings.Steps-1 do
      begin
        A := I*StepDepth;
        B := (I+1)*StepDepth;
        Y := I*StepRise;
        Mesh.Quad(Vec(SkirtX,Y-0.055,A),Vec(SkirtX,Y+0.223,A),
          Vec(SkirtX,Y+StepRise+0.223,B),Vec(SkirtX,Y+StepRise-0.055,B),
          Shade(Base,0.88),False);
      end;
    end;
  end;
  if Settings.Parts[spCeiling].Enabled then
    AddCeiling(Mesh,-Half,Half,0,EndZ,RoomHeight,Top+RoomHeight,
      Shade(HouseColor(Settings,spCeiling),0.90));
  if Settings.Parts[spRail].Enabled then
  begin
    RailX := -Half+0.087;
    Mesh.Tube(Vec(RailX,0.89,0.055),Vec(RailX,Top+0.86,EndZ-0.02),0.036,0.036,10,Rail);
    for I := 1 to Settings.Steps-1 do
      if I mod 3 = 1 then
      begin
        Z := I*StepDepth;
        Rise := I*StepRise+0.81;
        Mesh.Tube(Vec(-Half,Rise,Z),Vec(RailX,Rise+0.063,Z),
          0.020,0.019,7,Shade(Base,0.72));
      end;
  end;
  if Lamps <> nil then
  begin
    Count := Max(1,Ceil(EndZ/3.9));
    for I := 0 to Count-1 do
    begin
      Z := EndZ*(I+0.48)/Count;
      Y := Top*Z/EndZ+1.96;
      AddSconce(Mesh,Lamps,Vec(Half-0.002,Y,Z),Vec(-1,0,0),
        Shade(Base,0.67),HouseColor(Settings,spLight));
    end;
  end;
end;

procedure AddHall(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  Mouth, FloorY: Single; Direction: Integer; Lamps: TSceneLamps);
const
  DoorHalfWidth = 0.48;
  PanelHalfWidth = DoorHalfWidth-0.041;
  HandleOffset = DoorHalfWidth-0.165;
var
  Side: Integer;
  Half, Outer, BackZ, NearZ, FarZ, X, Y: Single;
  Wood, Trim, Wall, Ceiling, Art: Cardinal;

  procedure BackFace(L, B, R, T, Depth: Single; Color: Cardinal);
  var
    Z: Single;
  begin
    Z := BackZ-Direction*Depth;
    Mesh.Quad(Vec(L,FloorY+B,Z),Vec(R,FloorY+B,Z),Vec(R,FloorY+T,Z),
      Vec(L,FloorY+T,Z),Color,False);
  end;

begin
  Half := Settings.Width/2;
  Outer := Half+0.16+WingLength;
  BackZ := Mouth+Direction*HallDepth;
  NearZ := Min(Mouth,BackZ);
  FarZ := Max(Mouth,BackZ);
  Wood := HouseColor(Settings,spGround);
  Trim := HouseColor(Settings,spFoundation);
  Wall := HouseColor(Settings,spSideWall);
  Ceiling := HouseColor(Settings,spCeiling);
  if Settings.Parts[spGround].Enabled then
    AddFloor(Mesh,-Outer,Outer,NearZ,FarZ,FloorY,Settings.Seed+23+Direction,Wood);
  if Settings.Parts[spCeiling].Enabled then
    AddCeiling(Mesh,-Outer,Outer,NearZ,FarZ,FloorY+RoomHeight,FloorY+RoomHeight,Ceiling);

  if Settings.Parts[spSideWall].Enabled then
  begin
    // 奥の一面に扉と額を並べ、廊下の両端を室内の壁で閉じる。
    AddWall(Mesh,-Outer,BackZ,Outer,BackZ,FloorY,FloorY,Shade(Wall,0.98),Trim);
    for Side in Sides do
    begin
      AddWall(Mesh,Side*Half,Mouth,Side*Outer,Mouth,FloorY,FloorY,Shade(Wall,0.91),Trim);
      AddWall(Mesh,Side*Outer,NearZ,Side*Outer,FarZ,FloorY,FloorY,Shade(Wall,0.90),Trim);
      if Settings.Parts[spFoundation].Enabled then
      begin
        X := Side*Half;
        Mesh.Box(Vec(X-0.024,FloorY,Mouth-0.023),
          Vec(X+0.024,FloorY+RoomHeight,Mouth+0.023),Shade(Trim,1.06));
      end;
      X := Side*(Half+1.53);
      BackFace(X-DoorHalfWidth,0,X+DoorHalfWidth,2.20,0.012,Shade(Trim,0.84));
      BackFace(X-PanelHalfWidth,0.032,X+PanelHalfWidth,2.153,0.020,Shade(Trim,0.95));
      X := X-Side*HandleOffset;
      BackFace(X-0.024,1.022,X+0.024,1.082,0.025,Shade(Trim,0.68));
      X := X-Side*0.032;
      BackFace(X-0.050,1.043,X+0.050,1.060,0.036,Shade(Trim,1.44));
    end;
  end;
  if Settings.Parts[spSideWall].Enabled and Settings.Parts[spShrine].Enabled then
  begin
    Art := HouseColor(Settings,spShrine);
    Y := 1.14-0.04*Direction;
    BackFace(-0.345,Y,0.345,Y+0.54,0.021,Art);
    BackFace(-0.307,Y+0.035,0.307,Y+0.505,0.027,$D8CDBE);
    BackFace(-0.246,Y+0.095,0.246,Y+0.447,0.034,MixColor(Art,$777F84,0.63));
    BackFace(-0.206,Y+0.120,0.246,Y+0.232,0.038,MixColor(Art,$C6A887,0.51));
    BackFace(-0.246,Y+0.120,-0.099,Y+0.358,0.039,MixColor(Art,$9B9D8D,0.60));
  end;
  if Lamps <> nil then
    AddSconce(Mesh,Lamps,Vec(0,FloorY+1.82,BackZ-Direction*0.003),
      Vec(0,0,-Direction),Shade(Trim,0.67),HouseColor(Settings,spLight));
end;

function BuildHouseWorld(const Settings: TWorldSettings): TStepWorld;
var
  Lower, Stair, Upper: TMeshBuilder;
  Lamps: TSceneLamps;
  EndZ, Top: Single;
  I: Integer;
begin
  Result := Default(TStepWorld);
  Lower := Default(TMeshBuilder);
  Stair := Default(TMeshBuilder);
  Upper := Default(TMeshBuilder);
  EndZ := Settings.Steps*StepDepth;
  Top := Settings.Steps*StepRise;
  SetLength(Result.Chunks,3);
  Lamps := nil;
  if Settings.Parts[spLight].Enabled then Lamps := TSceneLamps.Create;
  try
    AddHall(Lower,Settings,0,0,-1,Lamps);
    AddFlight(Stair,Settings,EndZ,Top,Lamps);
    AddHall(Upper,Settings,EndZ,Top,1,Lamps);
    Result.Chunks[0].MinZ := -HallDepth;
    Result.Chunks[0].MaxZ := 0;
    Result.Chunks[0].Mesh := Lower.Finish;
    Result.Chunks[1].MinZ := 0;
    Result.Chunks[1].MaxZ := EndZ;
    Result.Chunks[1].Mesh := Stair.Finish;
    Result.Chunks[2].MinZ := EndZ;
    Result.Chunks[2].MaxZ := EndZ+HallDepth;
    Result.Chunks[2].Mesh := Upper.Finish;
    for I := 0 to High(Result.Chunks) do
      with Result.Chunks[I] do BakeLampLight(Mesh,Lamps,MinZ,MaxZ);
  finally
    Lamps.Free;
  end;
end;

end.

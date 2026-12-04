unit StepScene_Spiral;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 屋外のらせん階段と折り返し階段が共有する建物、通路、住宅街を構築する。

interface

uses StepScene_Settings, StepScene_World;

// 段数から最上階と扉の高さをそろえ、照明付きの区画を描画側に返す。
function BuildExteriorStairWorld(const Settings: TWorldSettings): TStepWorld;

implementation

uses System.Math, StepScene_Mesh, StepScene_Lighting, StepScene_Neighborhood, StepScene_Emergency;

const
  WallZ = SpiralWallZ;
  RailHeight = 0.98;
  HighViewExtent = 230.0;
  PlotPitchX = 13.5;
  PlotPitchZ = 12.5;
  PlotOriginZ = -3.5;
  TownFirstRow = -6;
  TownLastRow = 5;
  TownLastColumn = 6;
  TownRoadHalfWidth = 1.95;
  TownSidewalkWidth = 0.55;
  TownRoadY = -0.27;
  TownSidewalkY = -0.213;
  TownYardY = -0.207;
  SpiralColors: array[TScenePart] of Cardinal = (
    $929DA2,$596B76,$708897,$D3CFC0,$AA9B86,$DED9C4,
    $809263,$A1A9A7,$7F969B,$999894,$EBE6DB);

function PartColor(const Settings: TWorldSettings; Part: TScenePart): Cardinal;
begin
  Result := Settings.Parts[Part].Color;
  if Result = DefaultColors[Part] then Result := SpiralColors[Part];
end;

function Polar(AxisZ, Radius, Angle, Y: Double): TVec3;
begin
  Result := Vec(Radius*Cos(Angle),Y,AxisZ+Radius*Sin(Angle));
end;

procedure AddSector(var Mesh: TMeshBuilder; AxisZ, Inner, Outer, A, B, Y, Thick: Double;
  Color: Cardinal);
var
  A0, A1, B0, B1, Drop: TVec3;
begin
  A0 := Polar(AxisZ,Inner,A,Y);
  A1 := Polar(AxisZ,Outer,A,Y);
  B0 := Polar(AxisZ,Inner,B,Y);
  B1 := Polar(AxisZ,Outer,B,Y);
  Drop := Vec(0,-Thick,0);
  Mesh.Quad(A0,B0,B1,A1,Color);
  Mesh.Quad(Add(A0,Drop),Add(A1,Drop),Add(B1,Drop),Add(B0,Drop),Shade(Color,0.64));
  Mesh.Quad(A1,B1,Add(B1,Drop),Add(A1,Drop),Shade(Color,0.88));
  Mesh.Quad(A0,Add(A0,Drop),Add(B0,Drop),B0,Shade(Color,0.80));
  Mesh.Quad(A0,A1,Add(A1,Drop),Add(A0,Drop),Shade(Color,0.72));
  Mesh.Quad(B0,Add(B0,Drop),Add(B1,Drop),B1,Shade(Color,0.72));
end;

procedure AddDeckRails(var Mesh: TMeshBuilder; X, Z0, Z1, Y: Double; Color: Cardinal);
var
  I, Sections: Integer;
  Z: Double;
begin
  Mesh.Tube(Vec(X,Y+RailHeight,Z0),Vec(X,Y+RailHeight,Z1),0.032,0.032,9,Color);
  Mesh.Tube(Vec(X,Y+0.12,Z0),Vec(X,Y+0.12,Z1),0.019,0.019,7,Shade(Color,0.78));
  Sections := Max(1,Ceil((Z1-Z0)/0.35));
  for I := 0 to Sections do
  begin
    Z := Z0+(Z1-Z0)*I/Sections;
    Mesh.Tube(Vec(X,Y,Z),Vec(X,Y+RailHeight,Z),0.015,0.015,7,Color);
  end;
end;

procedure AddStair(var Mesh: TMeshBuilder; const Settings: TWorldSettings; Turns: Integer; Top: Double);
var
  I, Level: Integer;
  A, B, M, Outer, RailRadius, AHeight, Y, HalfY, StepAngle, AxisZ: Double;
  Bracket: TVec3;
  Metal, Rail, Support, Nose: Cardinal;
begin
  Outer := SpiralInnerRadius+Settings.Width;
  AxisZ := SpiralAxisZ(Settings.Width);
  RailRadius := Outer-0.024;
  StepAngle := 2*Pi*Turns/Settings.Steps;
  Metal := PartColor(Settings,spGround);
  Rail := PartColor(Settings,spRail);
  Support := PartColor(Settings,spFoundation);
  Nose := MixColor(Metal,$E4DEC3,0.58);

  if Settings.Parts[spGround].Enabled then
  begin
    Mesh.Box(Vec(SpiralInnerRadius,Top-0.13,AxisZ),Vec(Outer,Top,WallZ),Metal);
    // 踏面と踊り場の接続を、段鼻と同じ明るい細線で示す。
    Mesh.Quad(Vec(SpiralInnerRadius,Top+0.001,AxisZ+0.01),
      Vec(SpiralInnerRadius,Top+0.001,AxisZ+0.045),Vec(Outer,Top+0.001,AxisZ+0.045),
      Vec(Outer,Top+0.001,AxisZ+0.01),Nose);
  end;
  if Settings.Parts[spFoundation].Enabled then
  begin
    Mesh.Box(Vec(-0.32,-0.11,AxisZ-0.32),Vec(0.32,0.055,AxisZ+0.32),Shade(Support,0.87));
    Mesh.Tube(Vec(0,0,AxisZ),Vec(0,Top+0.83,AxisZ),0.145,0.145,20,Support);
    Mesh.Tube(Vec(0,0,AxisZ),Vec(0,0.15,AxisZ),0.23,0.21,20,Shade(Support,1.10));
    Mesh.Tube(Vec(0,Top+0.81,AxisZ),Vec(0,Top+0.91,AxisZ),0.16,0.09,16,Shade(Support,1.14));
    Mesh.Box(Vec(SpiralInnerRadius+0.04,Top-0.28,AxisZ),Vec(Outer-0.04,Top-0.13,WallZ),Support);
    Mesh.Tube(Vec(SpiralInnerRadius+0.13,Top-0.26,AxisZ+0.24),
      Vec(SpiralInnerRadius+0.13,Top-0.91,WallZ+0.02),0.036,0.036,7,Shade(Support,0.85));
    Mesh.Tube(Vec(Outer-0.13,Top-0.26,AxisZ+0.24),Vec(Outer-0.13,Top-0.91,WallZ+0.02),
      0.036,0.036,7,Shade(Support,0.85));
    // 外周の桁が壁に寄る位置で、鋼製の取付金物を外壁へ渡す。
    for Level := 0 to Turns-1 do
      for I := 0 to 1 do
      begin
        A := Pi/2-0.17+I*0.34;
        Y := Level*SpiralFloorHeight+SpiralFloorHeight*A/(2*Pi)-0.12;
        Bracket := Polar(AxisZ,Outer-0.036,A,Y);
        Mesh.Box(Vec(Bracket.X-0.046,Bracket.Y-0.035,Bracket.Z),
          Vec(Bracket.X+0.046,Bracket.Y+0.035,WallZ),Support);
        Mesh.Box(Vec(Bracket.X-0.095,Bracket.Y-0.105,WallZ-0.024),
          Vec(Bracket.X+0.095,Bracket.Y+0.105,WallZ+0.008),Shade(Support,0.86));
      end;
  end;

  for I := 0 to Settings.Steps-1 do
  begin
    A := I*StepAngle;
    B := (I+1)*StepAngle;
    M := (A+B)*0.5;
    AHeight := Top*I/Settings.Steps;
    Y := Top*(I+1)/Settings.Steps;
    HalfY := (AHeight+Y)*0.5;
    if Settings.Parts[spGround].Enabled then
    begin
      AddSector(Mesh,AxisZ,SpiralInnerRadius,Outer,A,M,Y,0.062,Metal);
      AddSector(Mesh,AxisZ,SpiralInnerRadius,Outer,M,B,Y,0.062,Metal);
      Mesh.Quad(Polar(AxisZ,SpiralInnerRadius+0.05,A+StepAngle*0.06,Y+0.002),
        Polar(AxisZ,SpiralInnerRadius+0.05,A+StepAngle*0.20,Y+0.002),
        Polar(AxisZ,Outer-0.035,A+StepAngle*0.20,Y+0.002),
        Polar(AxisZ,Outer-0.035,A+StepAngle*0.06,Y+0.002),Nose);
    end;
    if Settings.Parts[spFoundation].Enabled then
    begin
      Mesh.Tube(Polar(AxisZ,0.12,M,Y-0.10),Polar(AxisZ,Outer-0.08,M,Y-0.10),0.037,0.037,8,Support);
      Mesh.Quad(Polar(AxisZ,Outer-0.022,A,AHeight-0.052),Polar(AxisZ,Outer-0.022,B,Y-0.052),
        Polar(AxisZ,Outer-0.022,B,Y-0.20),Polar(AxisZ,Outer-0.022,A,AHeight-0.20),Shade(Support,0.90));
    end;
    if Settings.Parts[spRail].Enabled then
    begin
      Mesh.Tube(Polar(AxisZ,RailRadius,A,AHeight+RailHeight),Polar(AxisZ,RailRadius,M,HalfY+RailHeight),
        0.032,0.032,9,Rail);
      Mesh.Tube(Polar(AxisZ,RailRadius,M,HalfY+RailHeight),Polar(AxisZ,RailRadius,B,Y+RailHeight),
        0.032,0.032,9,Rail);
      Mesh.Tube(Polar(AxisZ,RailRadius,A,AHeight+0.22),Polar(AxisZ,RailRadius,B,Y+0.22),
        0.018,0.018,7,Shade(Rail,0.83));
      Mesh.Tube(Polar(AxisZ,RailRadius,A,Y-0.042),Polar(AxisZ,RailRadius,A,AHeight+RailHeight),
        0.021,0.021,8,Rail);
      Mesh.Tube(Polar(AxisZ,RailRadius,M,Y-0.042),Polar(AxisZ,RailRadius,M,HalfY+RailHeight),
        0.014,0.014,7,Rail);
      // 支柱側の短い手すりで中心側の開口を縁取る。
      Mesh.Tube(Polar(AxisZ,SpiralInnerRadius+0.055,A,AHeight+0.88),
        Polar(AxisZ,SpiralInnerRadius+0.055,B,Y+0.88),0.023,0.023,8,Rail);
      if not Odd(I) then
        Mesh.Tube(Polar(AxisZ,0.13,M,Y+0.84),Polar(AxisZ,SpiralInnerRadius+0.055,M,HalfY+0.88),
          0.018,0.018,7,Rail);
    end;
  end;
  if Settings.Parts[spRail].Enabled then
  begin
    AddDeckRails(Mesh,SpiralInnerRadius+0.055,AxisZ,WallZ-0.03,Top,Rail);
    AddDeckRails(Mesh,RailRadius,AxisZ,WallZ-0.03,Top,Rail);
  end;
end;

procedure AddFacade(var Mesh: TMeshBuilder; Wall: Cardinal; Turns: Integer; Top, DoorX, DoorWidth: Double);
var
  I, Level: Integer;
  X, Y, Roof: Double;
  Trim, Glass: Cardinal;
begin
  Trim := MixColor(Wall,$757D7A,0.52);
  Glass := MixColor(Wall,$597B89,0.76);
  Roof := Top+4.15;
  Mesh.Box(Vec(-6.30,-0.14,WallZ),Vec(6.48,Roof,WallZ+4.3),Wall);
  Mesh.Box(Vec(-6.42,0,WallZ-0.115),Vec(6.60,0.44,WallZ+0.06),Shade(Trim,0.89));
  for Level := 1 to Turns do
  begin
    Y := Level*SpiralFloorHeight;
    Mesh.Box(Vec(-6.38,Y-0.10,WallZ-0.065),Vec(6.58,Y+0.03,WallZ+0.06),Trim);
  end;
  Mesh.Box(Vec(-6.53,Roof-0.01,WallZ-0.23),Vec(6.72,Roof+0.18,WallZ+4.43),Shade(Trim,0.77));
  for I := -2 to 2 do
  begin
    X := I*2.38-0.35;
    if I > 0 then X := X+0.28;
    if I <> 0 then
      for Level := 0 to Turns do
      begin
        if (Level=Turns) and (Abs(X-DoorX)<0.73+0.38*DoorWidth) then Continue;
        Y := 1.04+Level*SpiralFloorHeight;
        Mesh.Box(Vec(X-0.63,Y-0.04,WallZ-0.049),Vec(X+0.63,Y+1.05,WallZ+0.02),Shade(Trim,0.80));
        Mesh.Box(Vec(X-0.57,Y,WallZ-0.058),Vec(X+0.57,Y+0.99,WallZ-0.046),Glass);
        Mesh.Box(Vec(X-0.014,Y,WallZ-0.071),Vec(X+0.014,Y+0.99,WallZ-0.056),Trim);
        Mesh.Box(Vec(X-0.69,Y-0.056,WallZ-0.15),Vec(X+0.69,Y-0.004,WallZ-0.035),Trim);
      end;
  end;

  Mesh.Tube(Vec(-1.63,0.04,WallZ-0.19),Vec(-1.63,Roof-0.27,WallZ-0.19),0.063,0.063,8,Trim);
  for I := 1 to Floor(Roof-0.37) do
    Mesh.Tube(Vec(-1.63,I,WallZ-0.19),Vec(-1.63,I+0.10,WallZ-0.19),0.078,0.078,8,Shade(Trim,0.79));
end;

procedure AddExit(var Mesh: TMeshBuilder; X, Width, Top: Double; Door: Cardinal);
var
  L, R: Double;
  Frame: Cardinal;
begin
  L := X-0.38*Width;
  R := X+0.38*Width;
  Frame := MixColor(Door,$3E5055,0.65);
  Mesh.Box(Vec(L-0.056,Top,WallZ-0.096),Vec(R+0.056,Top+2.14,WallZ+0.005),Frame);
  Mesh.Box(Vec(L,Top+0.026,WallZ-0.101),Vec(R,Top+2.068,WallZ-0.091),Door);
  Mesh.Box(Vec(L+0.075,Top+0.92,WallZ-0.153),Vec(R-0.075,Top+0.978,WallZ-0.096),Frame);
  Mesh.Box(Vec(L+0.10,Top+0.925,WallZ-0.166),Vec(R-0.10,Top+0.97,WallZ-0.151),$BAC1BB);
  Mesh.Box(Vec(R-0.27,Top+2.015,WallZ-0.144),Vec(R-0.05,Top+2.054,WallZ-0.099),Frame);
end;

procedure AddExitLight(var Mesh: TMeshBuilder; Lamps: TSceneLamps;
  X, Y: Double; Color: Cardinal);
begin
  Mesh.Box(Vec(X-0.107,Y+0.16,WallZ-0.27),Vec(X+0.107,Y+0.257,WallZ-0.023),Shade(Color,0.74));
  Mesh.Emission := 205;
  Mesh.Box(Vec(X-0.084,Y+0.142,WallZ-0.255),Vec(X+0.084,Y+0.180,WallZ-0.071),Color);
  Mesh.Emission := 0;
  AddSceneLamp(Lamps,Vec(X,Y-0.17,WallZ-0.56),3.8,0.86);
end;

procedure AddWallLight(var Mesh: TMeshBuilder; Lamps: TSceneLamps;
  Height: Double; Color: Cardinal);
begin
  AddSceneLamp(Lamps,Vec(-1.22,Height+2.17,WallZ-0.72),4.8,0.51);
  Mesh.Box(Vec(-1.35,Height+2.46,WallZ-0.27),Vec(-1.09,Height+2.55,WallZ-0.02),$6D7065);
  Mesh.Emission := 180;
  Mesh.Box(Vec(-1.33,Height+2.41,WallZ-0.25),Vec(-1.11,Height+2.47,WallZ-0.12),Color);
  Mesh.Emission := 0;
end;

procedure AddAlley(var Mesh: TMeshBuilder; const Settings: TWorldSettings; UpperFloors: Boolean);
var
  I: Integer;
  Tone, Paint, Trim: Cardinal;
  X, Z, AxisZ, Half: Double;
begin
  if Settings.Parts[spGround].Enabled then
  begin
    Tone := MixColor(PartColor(Settings,spGround),$B8B0A0,0.51);
    Mesh.Box(Vec(-15.0,-0.30,-19.0),Vec(16.0,-0.079,8.0),Shade(Tone,0.88));
    Mesh.Box(Vec(-4.60,-0.09,-17.0),Vec(5.42,0,WallZ),Tone);
    if Settings.SceneType=stSpiral then
    begin
      AxisZ := SpiralAxisZ(Settings.Width);
      Mesh.Box(Vec(SpiralInnerRadius-0.17,-0.025,AxisZ-3.02),
        Vec(SpiralInnerRadius+Settings.Width+0.17,0.006,AxisZ+0.03),Shade(Tone,1.05));
    end else
    begin
      Z := EmergencyCenterZ(Settings.Width)-EmergencyLaneOffset(Settings.Width);
      Half := Settings.Width/2+0.17;
      Mesh.Box(Vec(EmergencyRun/2-0.03,-0.025,Z-Half-0.87),
        Vec(EmergencyRun/2+LowerApproach[stEmergency]+0.20,0.006,Z+Half),Shade(Tone,1.05));
    end;
    for I := -7 to 1 do
    begin
      Z := I*2.8;
      Mesh.Box(Vec(-4.52,0.001,Z),Vec(5.34,0.002,Z+0.025),Shade(Tone,0.88));
    end;
    Mesh.Box(Vec(2.17,0.009,-2.85),Vec(2.56,0.017,-2.28),$676E6D);
    for I := 0 to 6 do
      Mesh.Box(Vec(2.205,0.017,-2.79+I*0.071),Vec(2.525,0.020,-2.77+I*0.071),$363F42);
  end;
  if Settings.Parts[spLandscape].Enabled then
  begin
    Paint := PartColor(Settings,spLandscape);
    Mesh.Box(Vec(-2.87,0,WallZ-1.05),Vec(-1.96,0.88,WallZ-0.18),Shade(Paint,0.76));
    Mesh.Box(Vec(-2.93,0.86,WallZ-1.10),Vec(-1.91,0.95,WallZ-0.10),Paint);
    Mesh.Box(Vec(-3.60,0,WallZ-0.50),Vec(-3.03,1.25,WallZ-0.08),$8B9493);
    Mesh.Tube(Vec(-4.48,0,-1.65),Vec(-4.48,2.32,-1.65),0.042,0.042,8,$93998F);
    AddTree(Mesh,5.84,-0.03,-4.06,3.1,Settings.Seed,0,Paint);
    AddTree(Mesh,-10.45,-0.03,-9.67,4.0,Settings.Seed,1,Shade(Paint,0.89));
  end;
  if Settings.Parts[spDistance].Enabled then
  begin
    Paint := PartColor(Settings,spDistance);
    Mesh.Box(Vec(-8.2,-0.14,-13.0),Vec(-4.74,3.42,1.88),Paint);
    Mesh.Box(Vec(-8.37,3.41,-13.2),Vec(-4.58,3.58,2.06),Shade(Paint,0.83));
    Mesh.Box(Vec(6.86,-0.14,-11.2),Vec(9.25,2.75,-4.68),Shade(Paint,1.07));
    Mesh.Box(Vec(-7.14,-0.14,-17.89),Vec(-1.93,4.34,-14.88),Shade(Paint,0.86));
    Mesh.Box(Vec(3.08,-0.14,-17.46),Vec(7.38,5.60,-14.41),Shade(Paint,1.12));
    for I := 0 to 5 do
    begin
      Z := -10.7+I*2.11;
      Mesh.Box(Vec(-4.74,1.18,Z),Vec(-4.65,2.62,Z+0.95),$657F88);
      Mesh.Box(Vec(-4.65,1.15,Z-0.03),Vec(-4.56,1.20,Z+0.99),Shade(Paint,0.73));
    end;
    if UpperFloors then
    begin
      Trim := Shade(Paint,0.67);
      for I := 0 to 2 do
      begin
        X := -6.25+I*1.70;
        AddFacadeWindow(Mesh,Vec(X,0.75,-14.88),Vec(0,0,1),1.14,1.16,Trim,$5B7C8A);
        AddFacadeWindow(Mesh,Vec(X,2.56,-14.88),Vec(0,0,1),1.14,1.01,Trim,$5B7C8A);
        AddFacadeWindow(Mesh,Vec(3.79+I*1.47,0.83,-14.41),Vec(0,0,1),1.02,1.12,Trim,$678B95);
        AddFacadeWindow(Mesh,Vec(3.79+I*1.47,3.20,-14.41),Vec(0,0,1),1.02,1.08,Trim,$678B95);
        Z := -10.17+I*1.89;
        AddFacadeWindow(Mesh,Vec(6.86,0.80,Z),Vec(-1,0,0),1.09,1.15,Trim,$5B7C8A);
      end;
    end;
  end;
end;

procedure AddTownGround(var Mesh: TMeshBuilder; X0, X1, Z0, Z1, Y: Single; Color: Cardinal);
begin
  Mesh.Quad(Vec(X0,Y,Z0),Vec(X0,Y,Z1),Vec(X1,Y,Z1),Vec(X1,Y,Z0),Color);
end;

procedure AddTownRoads(var Mesh: TMeshBuilder; Ground: Cardinal);
const
  StreetHalfX = (TownLastColumn+0.5)*PlotPitchX+TownRoadHalfWidth;
  StreetZ0 = PlotOriginZ+(TownFirstRow-0.5)*PlotPitchZ-TownRoadHalfWidth;
  StreetZ1 = PlotOriginZ+(TownLastRow+0.5)*PlotPitchZ+TownRoadHalfWidth;
  AlleyJunction = PlotOriginZ-1.5*PlotPitchZ;
var
  Column, Row: Integer;
  X, Z: Single;
  Asphalt, Paint: Cardinal;
begin
  Asphalt := MixColor(Ground,$515C63,0.65);
  Paint := MixColor(Asphalt,$E8E7D9,0.68);
  Mesh.Box(Vec(-HighViewExtent,-0.45,-HighViewExtent),
    Vec(HighViewExtent,-0.31,HighViewExtent),MixColor(Ground,$B5B8A7,0.67));
  AddTownGround(Mesh,-StreetHalfX,StreetHalfX,StreetZ0,StreetZ1,TownRoadY,Asphalt);

  // 中央街区は既存の裏手の敷地。南側から一本の路地をつないで出入りできるようにする。
  AddTownGround(Mesh,-18.30,18.30,AlleyJunction+TownRoadHalfWidth,
    PlotOriginZ+1.5*PlotPitchZ-TownRoadHalfWidth,-0.19,MixColor(Ground,$B3B1A7,0.60));
  Mesh.Quad(Vec(-1.10,TownRoadY+0.002,AlleyJunction),Vec(-1.10,0.003,-19.07),
    Vec(2.02,0.003,-19.07),Vec(2.02,TownRoadY+0.002,AlleyJunction),Asphalt);
  AddTownGround(Mesh,-1.10,2.02,-19.07,-9.90,0.003,Asphalt);
  AddTownGround(Mesh,-1.02,1.92,-10.11,-9.98,0.005,Paint);

  for Row := TownFirstRow to TownLastRow do
    for Column := -TownLastColumn to TownLastColumn-1 do
    begin
      X := (Column+0.5)*PlotPitchX;
      Z := PlotOriginZ+(Row-0.5)*PlotPitchZ-TownRoadHalfWidth;
      if ((Abs(X)>PlotPitchX) or (Row<-1) or (Row>2)) and (Odd(Row+Column)) then
        AddTownGround(Mesh,X-1.53,X+1.53,Z-0.18,Z-0.08,TownRoadY+0.002,Paint);
    end;
end;

procedure AddTownRoof(var Mesh: TMeshBuilder; X, Z, Width, Depth, Eave: Single;
  Variant: Integer; Wall, Roof: Cardinal);
var
  HalfSpan, HalfRidge, Ridge: Single;
  Across: Boolean;

  function P(AcrossRidge, AlongRidge, Y: Single): TVec3;
  begin
    if Across then Result := Vec(X+AlongRidge,Y,Z-AcrossRidge)
    else Result := Vec(X+AcrossRidge,Y,Z+AlongRidge);
  end;

begin
  if Variant = 3 then
  begin
    Mesh.Box(Vec(X-Width-0.12,Eave-0.04,Z-Depth-0.12),
      Vec(X+Width+0.12,Eave+0.14,Z+Depth+0.12),Roof);
    Exit;
  end;
  Across := Variant = 1;
  HalfSpan := Width;
  HalfRidge := Depth;
  if Across then
  begin
    HalfSpan := Depth;
    HalfRidge := Width;
  end;
  Ridge := Eave+0.61+0.18*Variant;
  Mesh.Triangle(P(-HalfSpan,-HalfRidge,Eave),P(0,-HalfRidge,Ridge),
    P(HalfSpan,-HalfRidge,Eave),Wall);
  Mesh.Triangle(P(HalfSpan,HalfRidge,Eave),P(0,HalfRidge,Ridge),
    P(-HalfSpan,HalfRidge,Eave),Wall);
  HalfSpan := HalfSpan+0.20;
  HalfRidge := HalfRidge+0.17;
  Mesh.Quad(P(-HalfSpan,-HalfRidge,Eave),P(-HalfSpan,HalfRidge,Eave),
    P(0,HalfRidge,Ridge),P(0,-HalfRidge,Ridge),Roof);
  Mesh.Quad(P(0,-HalfRidge,Ridge),P(0,HalfRidge,Ridge),
    P(HalfSpan,HalfRidge,Eave),P(HalfSpan,-HalfRidge,Eave),Shade(Roof,0.83));
end;

procedure AddTownResidence(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  PlotX, PlotZ: Single; Index: Integer; Detailed: Boolean);
const
  Sides: array[0..1] of Integer = (-1,1);
  Siding: array[0..3] of Cardinal = ($E8D5BC,$CCD6D3,$E4BB9D,$D5CFC7);
  Roofing: array[0..3] of Cardinal = ($536571,$5F6C7B,$82685B,$687471);
var
  X, Z, Width, Depth, Eave, Y, DoorZ, DoorX, EdgeZ: Single;
  Side, Level, Levels, Front, Style: Integer;
  Wall, Roof, Trim, Glass: Cardinal;
begin
  X := PlotX+0.94*(Random01(Settings.Seed,Index,761)-0.5);
  Z := PlotZ+0.84*(Random01(Settings.Seed,Index,762)-0.5);
  Width := 2.48+0.94*Random01(Settings.Seed,Index,763);
  Depth := 2.19+0.83*Random01(Settings.Seed,Index,764);
  Levels := 1+Ord(Random01(Settings.Seed,Index,765)>0.23);
  Style := Floor(4*Random01(Settings.Seed,Index,766));
  Eave := TownYardY+2.63*Levels+0.18+0.58*Random01(Settings.Seed,Index,768);
  Wall := MixColor(PartColor(Settings,spDistance),Siding[Style],0.68);
  Roof := MixColor(Roofing[Style],Wall,0.16);
  Trim := Shade(MixColor(Wall,$60696B,0.50),0.83);
  Glass := MixColor($60869B,Wall,0.12);

  Mesh.Box(Vec(X-Width,TownYardY,Z-Depth),Vec(X+Width,Eave,Z+Depth),Wall);
  AddTownRoof(Mesh,X,Z,Width,Depth,Eave,Style,Wall,Roof);
  for Level := 0 to Levels-1 do
  begin
    Y := TownYardY+0.88+Level*2.55;
    for Side in Sides do
    begin
      AddFacadeWindow(Mesh,Vec(X-Width*0.40,Y,Z+Side*Depth),Vec(0,0,Side),1.30,1.05,Trim,Glass);
      AddFacadeWindow(Mesh,Vec(X+Side*Width,Y,Z+Depth*0.33),Vec(Side,0,0),1.25,1.05,Trim,Glass);
      if Detailed then
      begin
        AddFacadeWindow(Mesh,Vec(X+Width*0.45,Y,Z+Side*Depth),Vec(0,0,Side),
          1.54,1.05,Trim,Glass);
        AddFacadeWindow(Mesh,Vec(X+Side*Width,Y,Z-Depth*0.42),Vec(Side,0,0),
          1.08,1.05,Trim,Glass);
      end;
    end;
  end;

  Front := Sides[Index mod 2];
  DoorX := X+Width*0.03;
  DoorZ := Z+Front*Depth;
  Mesh.Box(Vec(DoorX-0.43,TownYardY,DoorZ-0.044),
    Vec(DoorX+0.43,TownYardY+2.03,DoorZ+0.044),Shade(Trim,0.79));
  if Settings.Parts[spGround].Enabled then
  begin
    EdgeZ := PlotZ+Front*(PlotPitchZ*0.5-TownRoadHalfWidth);
    AddTownGround(Mesh,DoorX-0.51,DoorX+0.51,Min(DoorZ,EdgeZ),
      Max(DoorZ,EdgeZ),TownYardY+0.003,Shade(Wall,0.94));
  end;
end;

procedure AddUpperFloorBackdrop(var Mesh: TMeshBuilder; const Settings: TWorldSettings);
const
  PaveHalfX = PlotPitchX*0.5-TownRoadHalfWidth;
  PaveHalfZ = PlotPitchZ*0.5-TownRoadHalfWidth;
  YardHalfX = PaveHalfX-TownSidewalkWidth;
  YardHalfZ = PaveHalfZ-TownSidewalkWidth;
var
  Row, Column, Index: Integer;
  X, Z: Single;
  Ground, Walk, Yard, Green: Cardinal;
  Detailed: Boolean;
begin
  Ground := PartColor(Settings,spGround);
  Walk := MixColor(Ground,$D9D7C8,0.65);
  Green := PartColor(Settings,spLandscape);
  // 道路と敷地は床・地面、住宅は遠景の設定で個別に描画する。
  if Settings.Parts[spGround].Enabled then AddTownRoads(Mesh,Ground);

  for Row := TownFirstRow to TownLastRow do
    for Column := -TownLastColumn to TownLastColumn do
      if (Abs(Column)>=2) or (Row<-1) or (Row>=2) then
      begin
        Index := (Row-TownFirstRow)*(2*TownLastColumn+1)+Column+TownLastColumn;
        X := Column*PlotPitchX;
        Z := PlotOriginZ+Row*PlotPitchZ;
        Detailed := InRange(Row,-4,2) and (Abs(Column)<=4);
        if Settings.Parts[spGround].Enabled then
        begin
          Yard := MixColor(Walk,Ground,0.35);
          if Settings.Parts[spLandscape].Enabled and (Index mod 4<>0) then
            Yard := MixColor(Yard,Green,0.59);
          Mesh.Box(Vec(X-PaveHalfX,TownRoadY,Z-PaveHalfZ),
            Vec(X+PaveHalfX,TownSidewalkY,Z+PaveHalfZ),Walk);
          AddTownGround(Mesh,X-YardHalfX,X+YardHalfX,Z-YardHalfZ,Z+YardHalfZ,TownYardY,Yard);
        end;
        if Settings.Parts[spDistance].Enabled then
          AddTownResidence(Mesh,Settings,X,Z,Index,Detailed);
        if Detailed and (Index mod 3=0) and Settings.Parts[spLandscape].Enabled then
          Mesh.Ellipsoid(Vec(X-3.10,TownYardY+0.44,Z+3.03),
            Vec(0.66,0.45,0.37),7,4,Shade(Green,0.84));
      end;
end;

function BuildExteriorStairWorld(const Settings: TWorldSettings): TStepWorld;
var
  MeshBuilder: TMeshBuilder;
  Lamps: TSceneLamps;
  DoorX, Top: Double;
  Turns, Level: Integer;
begin
  Result := Default(TStepWorld);
  MeshBuilder := Default(TMeshBuilder);
  if Settings.SceneType=stEmergency then
  begin
    DoorX := EmergencyRun/2+EmergencyDoorTurn;
    Turns := EmergencyTurns(Settings.Steps);
  end else
  begin
    DoorX := SpiralInnerRadius+Settings.Width/2;
    Turns := SpiralTurns(Settings.Steps);
  end;
  Top := Turns*SpiralFloorHeight;
  AddAlley(MeshBuilder,Settings,Turns>1);
  if Turns > 1 then AddUpperFloorBackdrop(MeshBuilder,Settings);
  if Settings.SceneType=stEmergency then
    AddEmergencyStair(MeshBuilder,Settings,PartColor(Settings,spGround),
      PartColor(Settings,spRail),PartColor(Settings,spFoundation))
  else
    AddStair(MeshBuilder,Settings,Turns,Top);
  if Settings.Parts[spSideWall].Enabled then
    AddFacade(MeshBuilder,PartColor(Settings,spSideWall),Turns,Top,DoorX,Settings.Width);
  if Settings.Parts[spShrine].Enabled then AddExit(MeshBuilder,DoorX,Settings.Width,Top,PartColor(Settings,spShrine));

  SetLength(Result.Chunks,1);
  Lamps := TSceneLamps.Create;
  try
    if Settings.Parts[spLight].Enabled then
    begin
      AddExitLight(MeshBuilder,Lamps,DoorX,Top+2.28,PartColor(Settings,spLight));
      for Level := 0 to Turns-1 do
        AddWallLight(MeshBuilder,Lamps,Level*SpiralFloorHeight,PartColor(Settings,spLight));
    end;
    Result.Chunks[0].MinZ := -19;
    Result.Chunks[0].MaxZ := WallZ+4.43;
    if Turns > 1 then
    begin
      Result.Chunks[0].MinZ := -HighViewExtent;
      Result.Chunks[0].MaxZ := HighViewExtent;
    end;
    Result.Chunks[0].Mesh := MeshBuilder.Finish;
    BakeLampLight(Result.Chunks[0].Mesh,Lamps,Result.Chunks[0].MinZ,Result.Chunks[0].MaxZ);
  finally
    Lamps.Free;
  end;
end;

end.

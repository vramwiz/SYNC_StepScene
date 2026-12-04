unit StepScene_Neighborhood;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 坂の住宅街、コンクリート階段と中央の鋼管手すりを組み立てる。

interface

uses StepScene_Settings, StepScene_World, StepScene_Mesh;

// Origin は窓下辺の中央、Facing は外壁の外向き単位ベクトル。
// メートル単位の窓枠とガラスを、呼出側のメッシュへ外壁から少し離して追加する。
procedure AddFacadeWindow(var Mesh: TMeshBuilder; const Origin, Facing: TVec3;
  Width, Height: Single; Trim, Glass: Cardinal);
// 共通の初期色だけを住宅街用の配色で置き換える。
function NeighborhoodColor(const Settings: TWorldSettings; Part: TScenePart): Cardinal;
// 設定とシードから道路・階段・住宅の区画を生成し、描画側に返す。
function BuildNeighborhoodWorld(const Settings: TWorldSettings): TStepWorld;

implementation

uses System.Math, StepScene_Lighting;

const
  StepsPerBlock = 12;
  PlotPitch = 6.1;
  StreetHalfWidth = 17.0;
  LowRoadZ = -21.0;
  UpperRoadLength = 24.0;
  RoadFarEdge = 8.8;
  SidewalkNearEdge = 8.89;
  SidewalkFarEdge = 11.42;
  SidewalkHeight = 0.036;
  PlantingOffset = 10.20;
  Sides: array[0..1] of Integer = (-1,1);
  NeighborhoodColors: array[TScenePart] of Cardinal = (
    $BEB9AC, $97958B, $D2DBDF, $797870, $AA9B86, $BBC5C6,
    $5D892E, $7C9FB5, $E7DCC8, $ABB6BA, $EBE6DB);

function NeighborhoodColor(const Settings: TWorldSettings; Part: TScenePart): Cardinal;
begin
  Result := Settings.Parts[Part].Color;
  if Result = DefaultColors[Part] then Result := NeighborhoodColors[Part];
end;

function GradeAt(Z, EndZ: Single): Single;
begin
  Result := EnsureRange(Z,0.0,EndZ)*(StepRise/StepDepth);
end;

procedure AddGround(var Mesh: TMeshBuilder; X0, X1, Z0, Z1, Y0, Y1: Single;
  Color: Cardinal);
begin
  Mesh.Quad(Vec(X0,Y0,Z0),Vec(X0,Y1,Z1),Vec(X1,Y1,Z1),Vec(X1,Y0,Z0),Color);
end;

procedure AddStreet(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  Z0, Z1, Level: Single; Side: Integer);
var
  RoadZ0, RoadZ1, WalkEdge, SidewalkZ0, SidewalkZ1, Curb, X0, X1, Town: Single;
  I: Integer;
  Asphalt, Pavement, Sidewalk, CurbColor, LineColor: Cardinal;
begin
  if not Settings.Parts[spGround].Enabled then Exit;
  Pavement := NeighborhoodColor(Settings,spGround);
  Asphalt := MixColor($666A70,Pavement,0.35);
  CurbColor := Shade(Pavement,1.12);
  LineColor := MixColor($BFBAB0,Pavement,0.54);
  Town := Z1;
  if Side > 0 then Town := Z0;
  RoadZ0 := Min(Town+Side*3.0,Town+Side*RoadFarEdge);
  RoadZ1 := Max(Town+Side*3.0,Town+Side*RoadFarEdge);
  AddGround(Mesh,-StreetHalfWidth,StreetHalfWidth,Z0,Z1,Level-0.022,Level-0.022,Asphalt);
  WalkEdge := Town+Side*2.96;
  AddGround(Mesh,-StreetHalfWidth,StreetHalfWidth,Min(Town,WalkEdge),
    Max(Town,WalkEdge),Level,Level,Pavement);
  SidewalkZ0 := Min(Town+Side*SidewalkNearEdge,Town+Side*SidewalkFarEdge);
  SidewalkZ1 := Max(Town+Side*SidewalkNearEdge,Town+Side*SidewalkFarEdge);
  Sidewalk := MixColor(Pavement,$EAE5D9,0.42);
  Mesh.Box(Vec(-StreetHalfWidth,Level-0.022,SidewalkZ0),
    Vec(StreetHalfWidth,Level+SidewalkHeight,SidewalkZ1),Sidewalk);
  for I := -8 to 8 do
    AddGround(Mesh,I*1.94,I*1.94+0.016,SidewalkZ0,SidewalkZ1,
      Level+SidewalkHeight+0.001,Level+SidewalkHeight+0.001,Shade(Sidewalk,0.88));
  for I in Sides do
  begin
    Curb := RoadZ0;
    if I > 0 then Curb := RoadZ1;
    Mesh.Box(Vec(-StreetHalfWidth,Level-0.025,Curb-0.085),
      Vec(StreetHalfWidth,Level+0.028,Curb+0.085),CurbColor);
  end;
  for I := -6 to 6 do
  begin
    // 短く掠れた路側線と集水ます。
    X0 := I*2.45;
    X1 := X0+1.94;
    AddGround(Mesh,X0,X1,RoadZ0+0.28,RoadZ0+0.300,Level-0.015,Level-0.015,LineColor);
    AddGround(Mesh,X0,X1,RoadZ1-0.300,RoadZ1-0.28,Level-0.015,Level-0.015,LineColor);
    if I mod 3 = 1 then
    begin
      AddGround(Mesh,X0,X0+0.25,RoadZ1-0.22,RoadZ1-0.12,Level-0.010,Level-0.010,
        Shade(Asphalt,0.60));
      AddGround(Mesh,X0,X0+0.25,RoadZ0+0.12,RoadZ0+0.22,Level-0.010,Level-0.010,
        Shade(Asphalt,0.60));
    end;
  end;
end;

procedure AddStairBlock(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  First, Last: Integer; EndZ: Single);
var
  I, J, Side: Integer;
  Half, Z0, Z1, Y0, Y1, X0, X1, Offset: Single;
  Concrete, Stone, Soil, Tone: Cardinal;
begin
  Half := Settings.Width/2;
  Concrete := NeighborhoodColor(Settings,spGround);
  Stone := NeighborhoodColor(Settings,spFoundation);
  Soil := MixColor(NeighborhoodColor(Settings,spLandscape),Stone,0.22);
  for I := First to Last-1 do
  begin
    Z0 := I*StepDepth;
    Z1 := (I+1)*StepDepth;
    Y0 := I*StepRise;
    Y1 := (I+1)*StepRise;
    if Settings.Parts[spGround].Enabled then
    begin
      for J := 0 to 1 do
      begin
        X0 := -Half+Settings.Width*J/2;
        X1 := -Half+Settings.Width*(J+1)/2;
        Tone := Shade(Concrete,0.92+0.10*Random01(Settings.Seed,I,31)+0.025*J);
        AddGround(Mesh,X0,X1,Z0-0.012,Z1,Y1,Y1,Tone);
        Mesh.Quad(Vec(X0,Y0,Z0),Vec(X0,Y1-0.022,Z0),
          Vec(X1,Y1-0.022,Z0),Vec(X1,Y0,Z0),Tone);
        Mesh.Quad(Vec(X0,Y1-0.022,Z0),Vec(X0,Y1,Z0-0.012),
          Vec(X1,Y1,Z0-0.012),Vec(X1,Y1-0.022,Z0),Shade(Tone,1.11));
      end;
      // 型枠跡と踏まれて色の変わった部分を浅い色面で表す。
      AddGround(Mesh,-0.010,0.010,Z0+0.040,Z1,Y1+0.001,Y1+0.001,Shade(Concrete,0.77));
      Offset := (Random01(Settings.Seed,I,67)-0.5)*Half*1.6;
      Mesh.Triangle(Vec(Offset-Half*0.17,Y1+0.001,Z0+0.075),
        Vec(Offset+Half*0.06,Y1+0.001,Z0+0.103),
        Vec(Offset-Half*0.03,Y1+0.001,Z0+0.141),Shade(Tone,0.94),False);
    end;

    for Side in Sides do
    begin
      if Settings.Parts[spFoundation].Enabled then
        Mesh.Quad(Vec(Side*Half,Y0-0.44,Z0),Vec(Side*Half,Y1,Z0),
          Vec(Side*Half,Y1,Z1),Vec(Side*Half,Y0-0.32,Z1),Stone);

      if Settings.Parts[spLandscape].Enabled then
      begin
        X0 := Min(Side*Half,Side*StreetHalfWidth);
        X1 := Max(Side*Half,Side*StreetHalfWidth);
        AddGround(Mesh,X0,X1,Z0,Z1,GradeAt(Z0,EndZ)-0.06,GradeAt(Z1,EndZ)-0.06,Soil);
      end;
    end;
  end;
end;

procedure AddCenterRail(var Mesh: TMeshBuilder; First, Last, Steps: Integer; Color: Cardinal);
var
  A, B, Y0, Y1, Z, Y: Single;
  I: Integer;
begin
  A := First*StepDepth;
  B := Last*StepDepth;
  Y0 := First*StepRise;
  Y1 := Last*StepRise;
  Mesh.Tube(Vec(0,Y0+0.90,A),Vec(0,Y1+0.90,B),0.036,0.036,12,Color);
  Mesh.Tube(Vec(0,Y0+0.55,A),Vec(0,Y1+0.55,B),0.023,0.023,9,Shade(Color,0.86));
  for I := First to Last-1 do
    if I mod 4 = 0 then
    begin
      Z := I*StepDepth;
      Y := I*StepRise;
      Mesh.Box(Vec(-0.077,Y+0.005,Z-0.069),Vec(0.077,Y+0.191,Z+0.075),Shade(Color,0.74));
      Mesh.Tube(Vec(0,Y+0.11,Z+0.018),Vec(0,Y+0.91,Z+0.018),0.033,0.031,9,Color);
    end;
  if First = 0 then
  begin
    Mesh.Tube(Vec(0,0.90,0),Vec(0,0.90,-0.30),0.036,0.036,12,Color);
    Mesh.Ellipsoid(Vec(0,0.90,-0.30),Vec(0.036,0.036,0.037),8,4,Color);
  end;
  if Last = Steps then
  begin
    Mesh.Tube(Vec(0,Y1,B),Vec(0,Y1+0.90,B),0.033,0.031,9,Color);
    Mesh.Tube(Vec(0,Y1+0.90,B),Vec(0,Y1+0.90,B+0.30),0.036,0.036,12,Color);
    Mesh.Ellipsoid(Vec(0,Y1+0.90,B+0.30),Vec(0.036,0.036,0.037),8,4,Color);
  end;
end;

procedure AddFacadeWindow(var Mesh: TMeshBuilder; const Origin, Facing: TVec3;
  Width, Height: Single; Trim, Glass: Cardinal);
var
  Across: TVec3;

  function P(X,Y,D: Single): TVec3;
  begin
    Result := Add(Origin,Add(Scale(Across,X),Vec(Facing.X*D,Y,Facing.Z*D)));
  end;

  procedure Face(L,B,R,T,D: Single; Color: Cardinal);
  begin
    Mesh.Quad(P(L,B,D),P(R,B,D),P(R,T,D),P(L,T,D),Color,False);
  end;

begin
  Across := Cross(Vec(0,1,0),Facing);
  Face(-Width/2-0.044,-0.038,Width/2+0.044,Height+0.038,0.010,Shade(Trim,0.86));
  Face(-Width/2,0,Width/2,Height,0.017,Glass);
  Face(-Width/2,0,Width/2,Height*0.35,0.023,Shade(Glass,0.81));
  Face(-Width/2+0.027,0,-Width*0.27,Height,0.024,MixColor(Glass,Trim,0.48));
  Face(-0.012,0,0.012,Height,0.025,Trim);
  Face(-Width/2,Height*0.45,Width/2,Height*0.45+0.016,0.025,Shade(Trim,0.94));
end;

procedure AddHouse(var Mesh: TMeshBuilder; X, Y, Z, Width, Depth, Height, GroundLevel: Single;
  Side: Integer; Paint, Stone: Cardinal; Variant: Integer);
var
  L, R, A, B, Eave, Ridge, Interior, H, Offset: Single;
  I, J, Floors: Integer;
  Roof, Trim, Glass, Wood: Cardinal;
begin
  L := X-Width/2;
  R := X+Width/2;
  A := Z-Depth/2;
  B := Z+Depth/2;
  Eave := Y+Height;
  Ridge := Eave+0.66+0.11*(Variant mod 3);
  Roof := MixColor($474F5B,Paint,0.13);
  Trim := MixColor($5B5C57,Paint,0.55);
  Glass := MixColor($507A96,Paint,0.15);
  Wood := MixColor($69594D,Paint,0.20);

  Mesh.Box(Vec(L-0.15,Min(Y-1.39,GroundLevel-0.30),A-0.11),Vec(R+0.15,Y+0.15,B+0.11),Stone);
  Mesh.Box(Vec(L,Y+0.15,A),Vec(R,Eave,B),Paint);
  Mesh.Box(Vec(L-0.045,Y+0.14,A-0.045),Vec(R+0.045,Y+0.29,B+0.045),Trim);
  if Height>4.1 then
    Mesh.Box(Vec(L-0.027,Y+2.55,A-0.028),Vec(R+0.027,Y+2.685,B+0.028),Shade(Paint,0.84));
  Mesh.Triangle(Vec(L,Eave,A-0.003),Vec(X,Ridge,A-0.003),Vec(R,Eave,A-0.003),Paint);
  Mesh.Triangle(Vec(R,Eave,B+0.003),Vec(X,Ridge,B+0.003),Vec(L,Eave,B+0.003),Paint);
  Mesh.Box(Vec(L-0.25,Eave-0.11,A-0.23),Vec(R+0.25,Eave+0.039,B+0.23),Shade(Trim,0.80));
  Mesh.Quad(Vec(L-0.28,Eave,A-0.24),Vec(L-0.28,Eave,B+0.24),
    Vec(X,Ridge,B+0.24),Vec(X,Ridge,A-0.24),Roof);
  Mesh.Quad(Vec(X,Ridge,A-0.24),Vec(X,Ridge,B+0.24),
    Vec(R+0.28,Eave,B+0.24),Vec(R+0.28,Eave,A-0.24),Shade(Roof,0.86));
  Mesh.Tube(Vec(X,Ridge+0.018,A-0.257),Vec(X,Ridge+0.018,B+0.257),0.064,0.064,8,Roof);

  Interior := L;
  if Side < 0 then Interior := R;
  Floors := 1;
  if Height >= 4.1 then Floors := 2;
  for I := 0 to Floors-1 do
  begin
    H := Y+0.85+I*2.16;
    for J in Sides do
      AddFacadeWindow(Mesh,Vec(Interior,H,Z+J*Depth*0.23),Vec(-Side,0,0),
        Min(1.40,Depth*0.26),0.94,Trim,Glass);
    AddFacadeWindow(Mesh,Vec(X-Width*0.23,H,A),Vec(0,0,-1),Width*0.28,0.98,Trim,Glass);
    AddFacadeWindow(Mesh,Vec(X+Width*0.20,H,B),Vec(0,0,1),Width*0.33,0.98,Trim,Glass);
  end;

  Offset := X+Width*0.21;
  Mesh.Box(Vec(Offset-0.45,Y+0.20,A-0.055),Vec(Offset+0.45,Y+1.98,A-0.006),Wood);
  Mesh.Box(Vec(Offset-0.47,Y+2.01,A-0.32),Vec(Offset+0.48,Y+2.09,A+0.01),Roof);
  Mesh.Tube(Vec(Interior-Side*0.033,Y+0.25,B-0.17),
    Vec(Interior-Side*0.033,Eave-0.11,B-0.17),0.030,0.030,7,Trim);
  if (Variant mod 2 = 0) and (Floors > 1) then
  begin
    Offset := Interior-Side*0.57;
    Mesh.Box(Vec(Min(Interior,Offset),Y+2.70,Z-1.39),
      Vec(Max(Interior,Offset),Y+2.84,Z+1.39),Stone);
    Mesh.Tube(Vec(Offset,Y+3.51,Z-1.39),Vec(Offset,Y+3.51,Z+1.39),0.022,0.022,7,Trim);
    for I := 0 to 7 do
      Mesh.Tube(Vec(Offset,Y+2.82,Z-1.39+I*2.78/7),
        Vec(Offset,Y+3.51,Z-1.39+I*2.78/7),0.013,0.013,6,Trim);
  end;
end;

procedure AddPole(var Mesh: TMeshBuilder; const P: TVec3; Height: Single;
  Color: Cardinal);
var
  Top: TVec3;
begin
  Top := Add(P,Vec(0,Height,0));
  Mesh.Tube(P,Top,0.132,0.070,10,Color);
  Mesh.Tube(Add(P,Vec(0,0.31,0)),Add(P,Vec(0,0.64,0)),0.134,0.132,10,$927642);
  Mesh.Tube(Add(Top,Vec(-0.61,-0.28,0)),Add(Top,Vec(0.70,-0.28,0)),
    0.032,0.032,7,Shade(Color,0.82));
  Mesh.Box(Add(Top,Vec(-0.22,-1.29,-0.13)),Add(Top,Vec(0.20,-0.89,0.14)),Shade(Color,0.80));
end;

procedure AddWire(var Mesh: TMeshBuilder; const A, B: TVec3; Sag: Single);
var
  I: Integer;
  T: Single;
  Delta, P0, P1: TVec3;
begin
  P0 := A;
  Delta := Subtract(B,A);
  for I := 1 to 11 do
  begin
    T := I/11;
    P1 := Add(A,Scale(Delta,T));
    P1.Y := P1.Y-Sag*4*T*(1-T);
    Mesh.Tube(P0,P1,0.010,0.010,4,$494B46);
    P0 := P1;
  end;
end;

procedure AddStreetLight(var Mesh: TMeshBuilder; Lamps: TSceneLamps;
  P: TVec3; Side: Integer; Color: Cardinal);
var
  Top, Lamp: TVec3;
begin
  Top := Add(P,Vec(0,3.48,0));
  Lamp := Add(Top,Vec(-Side*0.67,0.36,-0.055));
  Mesh.Tube(P,Top,0.062,0.035,9,Color);
  Mesh.Tube(Top,Lamp,0.031,0.025,7,Color);
  Mesh.Box(Add(Lamp,Vec(-0.21,-0.035,-0.115)),Add(Lamp,Vec(0.21,0.075,0.115)),Shade(Color,0.82));
  Mesh.Emission := 232;
  Mesh.Box(Add(Lamp,Vec(-0.18,-0.070,-0.094)),Add(Lamp,Vec(0.18,-0.031,0.094)),$EFE5C9);
  Mesh.Emission := 0;
  AddSceneLamp(Lamps,Add(Lamp,Vec(0,-0.55,0)),4.9,0.90);
end;

function BuildNeighborhoodWorld(const Settings: TWorldSettings): TStepWorld;
var
  Builders: TArray<TMeshBuilder>;
  Lamps: TSceneLamps;
  I, J, First, Last, Chunk, LastChunk, Side, Count: Integer;
  SidewalkTrees: array[Boolean] of Integer;
  UpperSidewalk: Boolean;
  EndZ, EndY, Half, X, Y, Z, H, W, D: Single;
  Stone, HousePaint, Paint, Green, PowerColor: Cardinal;
  Pole, PrevPole: TVec3;

  function At(Z: Single): Integer;
  begin
    if Z < 0 then Exit(0);
    if Z >= EndZ then Exit(LastChunk);
    Result := 1+Floor(Z/(StepDepth*StepsPerBlock));
  end;

begin
  Result := Default(TStepWorld);
  EndZ := Settings.Steps*StepDepth;
  EndY := Settings.Steps*StepRise;
  Half := Settings.Width/2;
  Stone := NeighborhoodColor(Settings,spFoundation);
  HousePaint := NeighborhoodColor(Settings,spShrine);
  Green := NeighborhoodColor(Settings,spLandscape);
  PowerColor := NeighborhoodColor(Settings,spDogs);
  LastChunk := (Settings.Steps+StepsPerBlock-1) div StepsPerBlock+1;
  SetLength(Builders,LastChunk+1);
  SetLength(Result.Chunks,LastChunk+1);
  Result.Chunks[0].MinZ := LowRoadZ;
  Result.Chunks[0].MaxZ := 0;
  Result.Chunks[LastChunk].MinZ := EndZ;
  Result.Chunks[LastChunk].MaxZ := EndZ+UpperRoadLength;
  AddStreet(Builders[0],Settings,LowRoadZ,0,0,-1);
  AddStreet(Builders[LastChunk],Settings,EndZ,EndZ+UpperRoadLength,EndY,1);
  for Chunk := 1 to LastChunk-1 do
  begin
    First := (Chunk-1)*StepsPerBlock;
    Last := Min(Settings.Steps,Chunk*StepsPerBlock);
    Result.Chunks[Chunk].MinZ := First*StepDepth;
    Result.Chunks[Chunk].MaxZ := Last*StepDepth;
    AddStairBlock(Builders[Chunk],Settings,First,Last,EndZ);
    if Settings.Parts[spRail].Enabled then
      AddCenterRail(Builders[Chunk],First,Last,Settings.Steps,NeighborhoodColor(Settings,spRail));
  end;

  if Settings.Parts[spShrine].Enabled then
  begin
    Count := Ceil((EndZ+2.5)/PlotPitch);
    for I := 0 to Count-1 do
      for Side in Sides do
      begin
        Z := -1.03+I*PlotPitch+0.68*Ord(Side>0)+0.68*(Random01(Settings.Seed,I,230+Ord(Side>0))-0.5);
        W := 3.5+1.38*Random01(Settings.Seed,I,247+Ord(Side>0));
        D := 4.1+1.72*Random01(Settings.Seed,I,253+Ord(Side>0));
        H := 3.47+1.60*Random01(Settings.Seed,I,269+Ord(Side>0));
        X := Side*(Half+0.83+W/2+0.62*Random01(Settings.Seed,I,289+Ord(Side>0)));
        Y := GradeAt(Z+0.35,EndZ)+0.78;
        case (I+Ord(Side>0)) mod 3 of
          0: Paint := MixColor(HousePaint,$F3E8D2,0.44);
          1: Paint := MixColor(HousePaint,$C8DAE1,0.52);
          else Paint := MixColor(HousePaint,$CAA77F,0.34);
        end;
        AddHouse(Builders[At(Z)],X,Y,Z,W,D,H,GradeAt(Z-D/2-0.11,EndZ),Side,
          Shade(Paint,0.91+0.13*Random01(Settings.Seed,I,311+Ord(Side>0))),Stone,I+Ord(Side>0));
      end;
    for I := -1 to 1 do
    begin
      X := I*6.34-1.25;
      AddHouse(Builders[0],X,0.05,LowRoadZ+3.8+0.38*I,4.76,4.1,4.82-0.34*I,0,-1,
        Shade(HousePaint,0.93+0.052*(I+1)),Stone,I+1);
      AddHouse(Builders[LastChunk],X,EndY+0.05,EndZ+14.62+0.65*I,4.86,4.45,4.70+0.37*I,EndY,1,
        Shade(HousePaint,0.97+0.039*(I+1)),Stone,I+3);
    end;
  end;

  if Settings.Parts[spDogs].Enabled then
  begin
    Count := 2+Floor(EndZ/8.2);
    PrevPole := Default(TVec3);
    for I := 0 to Count-1 do
    begin
      Z := -2.45+I*8.2;
      X := Half+0.99;
      Y := GradeAt(Z,EndZ)+0.17;
      Pole := Vec(X,Y+5.74,Z);
      AddPole(Builders[At(Z)],Vec(X,Y,Z),6.02,PowerColor);
      if I > 0 then
        for J := 0 to 2 do
          AddWire(Builders[At((PrevPole.Z+Z)/2)],Add(PrevPole,Vec((J-1)*0.42,0,0)),
            Add(Pole,Vec((J-1)*0.42,0,0)),0.42);
      if I mod 2 = 1 then
        AddWire(Builders[At(Z)],Add(Pole,Vec(0.19,-0.58,0)),
          Vec(-Half-2.42,GradeAt(Z+2.05,EndZ)+3.62,Z+2.05),0.35);
      PrevPole := Pole;
    end;
    // 引込線を道路の反対側へ伸ばす。
    AddWire(Builders[0],Vec(Half+1.21,5.91,-2.45),Vec(-Half-2.26,4.90,-4.65),0.29);
    AddWire(Builders[0],Vec(Half+0.81,5.91,-2.45),Vec(-Half-2.84,4.80,0.70),0.41);
  end;

  if Settings.Parts[spLandscape].Enabled then
  begin
    SidewalkTrees[False] := 0;
    SidewalkTrees[True] := 0;
    Count := Min(Settings.TreeCount,8+Settings.Steps div 3);
    for I := 0 to Count-1 do
    begin
      Side := Sides[I mod 2];
      Z := -3.9+(EndZ+11.4)*(I+0.68*Random01(Settings.Seed,I,402))/Max(1,Count);
      if (Z < 0) or (Z >= EndZ) then
      begin
        UpperSidewalk := Z >= EndZ;
        X := Side*(3.05+3.12*(SidewalkTrees[UpperSidewalk] div 2)+
          0.30*Random01(Settings.Seed,I,403));
        Inc(SidewalkTrees[UpperSidewalk]);
        Z := -PlantingOffset;
        if UpperSidewalk then Z := EndZ+PlantingOffset;
        Y := GradeAt(Z,EndZ)+SidewalkHeight;
        if Settings.Parts[spGround].Enabled then
          AddGround(Builders[At(Z)],X-0.49,X+0.49,Z-0.44,Z+0.44,Y+0.002,Y+0.002,
            MixColor(Stone,$514837,0.62));
      end else
      begin
        W := 2.18+4.66*Sqr(Random01(Settings.Seed,I,403));
        X := Side*(Half+W);
        Y := GradeAt(Z,EndZ)+0.05;
      end;
      H := 2.2+2.65*Random01(Settings.Seed,I,404);
      AddTree(Builders[At(Z)],X,Y,Z,H,Settings.Seed,I,Shade(Green,0.92));
    end;
    Count := Min(Settings.GrassCount,22+Settings.Steps*2);
    for I := 0 to Count-1 do
    begin
      Side := Sides[I mod 2];
      Z := 0.055+Max(0.1,EndZ-0.11)*Random01(Settings.Seed,I,481);
      X := Side*(Half+0.77+1.88*Sqr(Random01(Settings.Seed,I,482)));
      Y := GradeAt(Z,EndZ)+0.10;
      AddGrass(Builders[At(Z)],X,Y,Z,0.16+0.31*Random01(Settings.Seed,I,483),
        Settings.Seed,I,Shade(Green,1.18));
    end;
  end;

  Lamps := nil;
  if Settings.Parts[spLight].Enabled then Lamps := TSceneLamps.Create;
  try
    if Lamps <> nil then
    begin
      Count := 2+Floor(EndZ/8.8);
      for I := 0 to Count-1 do
      begin
        Z := -1.4+(EndZ+3.2)*I/(Count-1);
        Side := Sides[I mod 2];
        X := Side*(Half+0.77);
        AddStreetLight(Builders[At(Z)],Lamps,Vec(X,GradeAt(Z,EndZ)+0.17,Z),
          Side,NeighborhoodColor(Settings,spLight));
      end;
    end;
    for Chunk := 0 to LastChunk do
      with Result.Chunks[Chunk] do
      begin
        Mesh := Builders[Chunk].Finish;
        BakeLampLight(Mesh,Lamps,MinZ-4,MaxZ+4);
      end;
  finally
    Lamps.Free;
  end;
end;

end.

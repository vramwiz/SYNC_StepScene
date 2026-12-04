unit StepScene_World;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 石段と神社の周囲をワールド座標に配置する。長い階段は区画単位で描画範囲を絞る。

interface

uses StepScene_Mesh, StepScene_Settings;

type
  TWorldChunk = record
    MinZ, MaxZ: Single;
    Mesh: TSceneMesh;
  end;
  TStepWorld = record
    Chunks: TArray<TWorldChunk>;
    Mountains: TSceneMesh;
  end;

// 設定から描画用メッシュを再生成し、呼出側に所有権を渡す。
function BuildWorld(const Settings: TWorldSettings): TStepWorld;
// 屋外各種で同じ植生のメッシュを使う。
procedure AddGrass(var Mesh: TMeshBuilder; X, Y, Z, Size: Single;
  Seed, Index: Integer; Color: Cardinal);
procedure AddTree(var Mesh: TMeshBuilder; X, Y, Z, Height: Single;
  Seed, Index: Integer; Color: Cardinal);

implementation

uses System.Math, StepScene_House, StepScene_Lighting, StepScene_Neighborhood,
  StepScene_School, StepScene_Shrine, StepScene_Spiral;

const
  StepsPerChunk = 14;
  LowerLength = 27.0;
  UpperLength = 39.0;
  TerrainWidth = 38.0;
  BothSides: array[0..1] of Integer = (-1, 1);
  TerrainOffsets: array[0..7] of Single = (0.00, 0.52, 1.2, 2.8, 5.2, 9.0, 16.0, 38.0);

function BankY(Along, EndZ, Outward: Single): Single;
var
  Shoulder: Single;
begin
  Shoulder := Min(Outward/7, 1.0);
  Result := EnsureRange(Along, 0.0, EndZ) * (StepRise/StepDepth) - 0.12 +
    Shoulder * (0.26 + 0.44*Sin(Along*0.45 + Outward*0.82)) +
    Shoulder * Shoulder * (0.52+0.60*Sin(Along*0.16+Outward*0.31));
end;

function PavedHalfWidth(HalfWidth, Z, EndZ: Single): Single;
var
  T, Extra: Single;
begin
  if Z < 0 then
  begin
    T := Min(1.0,-Z/2.8);
    Extra := 1.28;
  end else
  begin
    T := EnsureRange((Z-EndZ)/7,0.0,1.0);
    Extra := Max(0,5.05-HalfWidth);
  end;
  Result := HalfWidth + Extra*T*T*(3-2*T);
end;

procedure AddBankStrip(var Mesh: TMeshBuilder; Side: Integer; NearHalf, FarHalf, EndZ,
  NearZ, FarZ: Single; Seed, Row: Integer; Color: Cardinal);
var
  I: Integer;
  Inner, Outer: Single;
  A, B, C, D: TVec3;
  Tone: Cardinal;
begin
  for I := Low(TerrainOffsets) to High(TerrainOffsets)-1 do
  begin
    Inner := TerrainOffsets[I];
    Outer := TerrainOffsets[I+1];
    A := Vec(Side*(NearHalf+Inner), BankY(NearZ, EndZ, Inner), NearZ);
    B := Vec(Side*(FarHalf+Inner), BankY(FarZ, EndZ, Inner), FarZ);
    C := Vec(Side*(FarHalf+Outer), BankY(FarZ, EndZ, Outer), FarZ);
    D := Vec(Side*(NearHalf+Outer), BankY(NearZ, EndZ, Outer), NearZ);
    Tone := Shade(Color, 0.91+0.11*Random01(Seed, Row, I+2+Ord(Side>0)*11));
    if Side > 0 then Mesh.Quad(A,B,C,D,Tone)
    else Mesh.Quad(D,C,B,A,Tone);
  end;
end;

procedure AddLanding(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  A, B, Level: Single; IsUpper: Boolean);
var
  Half, Z0, Z1, X, Z, W, L, NearHalf, FarHalf, EndZ: Single;
  Rows, I, J, Side: Integer;
  Stone, Green, Tone: Cardinal;
begin
  Half := Settings.Width/2;
  EndZ := Settings.Steps*StepDepth;
  Stone := Settings.Parts[spGround].Color;
  Green := MixColor(Settings.Parts[spLandscape].Color,$7D7766,0.33);
  Rows := Ceil(B-A);
  for I := 0 to Rows-1 do
  begin
    Z0 := A+(B-A)*I/Rows;
    Z1 := A+(B-A)*(I+1)/Rows;
    NearHalf := PavedHalfWidth(Half,Z0,EndZ);
    FarHalf := PavedHalfWidth(Half,Z1,EndZ);
    if Settings.Parts[spGround].Enabled then
    begin
      for J := -2 to 1 do
      begin
        X := J*Half/2;
        Tone := Shade(Stone, 0.92+0.14*Random01(Settings.Seed,I,40+J+Ord(IsUpper)*7));
        Mesh.Quad(Vec(X,Level,Z0),Vec(X,Level,Z1),Vec(X+Half/2,Level,Z1),
          Vec(X+Half/2,Level,Z0),Tone);
      end;
      if I > 0 then
        Mesh.Quad(Vec(-Half,Level+0.002,Z0-0.010),Vec(-Half,Level+0.002,Z0+0.014),
          Vec(Half,Level+0.002,Z0+0.014),Vec(Half,Level+0.002,Z0-0.010),Shade(Stone,0.76));
      Tone := Shade(Stone, 0.91+0.08*Random01(Settings.Seed,I,62));
      Mesh.Quad(Vec(-NearHalf,Level,Z0),Vec(-FarHalf,Level,Z1),Vec(-Half,Level,Z1),
        Vec(-Half,Level,Z0),Tone);
      Mesh.Quad(Vec(Half,Level,Z0),Vec(Half,Level,Z1),Vec(FarHalf,Level,Z1),
        Vec(NearHalf,Level,Z0),Tone);
      for Side in BothSides do
        Mesh.Quad(Vec(Side*NearHalf,Level,Z0),Vec(Side*FarHalf,Level,Z1),
          Vec(Side*FarHalf,Level-0.12,Z1),Vec(Side*NearHalf,Level-0.12,Z0),Tone,False);
    end;
    if Settings.Parts[spLandscape].Enabled then
      for Side in BothSides do
        AddBankStrip(Mesh, Side, NearHalf, FarHalf, EndZ, Z0, Z1,
          Settings.Seed, 3001+I+Ord(IsUpper)*90, Green);
  end;
  if Settings.Parts[spGround].Enabled then
  begin
    // 参道の小粒と目地は水平面上のポリゴンとして置く。
    for I := 0 to 279 do
    begin
      Z := A+0.2+(B-A-0.4)*Random01(Settings.Seed,I,72+Ord(IsUpper));
      X := (Random01(Settings.Seed,I,71)*2-1)*PavedHalfWidth(Half,Z,EndZ)*0.97;
      W := 0.013+0.040*Random01(Settings.Seed,I,76);
      L := 0.012+0.036*Random01(Settings.Seed,I,77);
      Tone := Shade(Stone, 0.78+0.34*Random01(Settings.Seed,I,78));
      Mesh.Triangle(Vec(X,Level+0.006,Z),Vec(X-W,Level+0.006,Z+L),
        Vec(X+W,Level+0.006,Z+L*0.72),Tone,False);
    end;
  end;
end;

procedure AddStep(var Mesh: TMeshBuilder; const Settings: TWorldSettings; Index: Integer);
var
  Half, A, B, Top, Bottom, X0, X1, Joint, X, Width, SideY, EndZ: Single;
  Stone, Base, Wall, Green, Tone: Cardinal;
  I, Side: Integer;
begin
  Half := Settings.Width/2;
  A := Index*StepDepth;
  B := (Index+1)*StepDepth;
  Top := (Index+1)*StepRise;
  Bottom := Top-StepRise;
  EndZ := Settings.Steps*StepDepth;
  Stone := Settings.Parts[spGround].Color;
  Base := Settings.Parts[spFoundation].Color;
  Wall := Settings.Parts[spSideWall].Color;
  Green := MixColor(Settings.Parts[spLandscape].Color,$777364,0.17);
  if Settings.Parts[spGround].Enabled then
  begin
    X0 := -Half;
    for I := 1 to 4 do
    begin
      X1 := Half;
      if I < 4 then
        X1 := -Half + Half*(I/2+0.13*(Random01(Settings.Seed,Index,13+I)-0.5));
      Tone := Shade(Stone, 0.89+0.20*Random01(Settings.Seed,Index,I));
      Mesh.Quad(Vec(X0,Top,A-0.013),Vec(X0,Top,B),Vec(X1,Top,B),
        Vec(X1,Top,A-0.013),Tone);
      Mesh.Quad(Vec(X0,Bottom,A),Vec(X0,Top-0.026,A),Vec(X1,Top-0.026,A),
        Vec(X1,Bottom,A),Shade(Tone,0.94));
      Mesh.Quad(Vec(X0,Top-0.026,A),Vec(X0,Top,A-0.013),Vec(X1,Top,A-0.013),
        Vec(X1,Top-0.026,A),Shade(Tone,1.11));
      if I < 4 then
      begin
        Joint := 0.0065 + 0.0045*Random01(Settings.Seed,Index,19+I);
        Mesh.Quad(Vec(X1-Joint,Top+0.001,A-0.009),Vec(X1-Joint,Top+0.001,B-0.007),
          Vec(X1+Joint,Top+0.001,B-0.007),Vec(X1+Joint,Top+0.001,A-0.009),
          Shade(Stone,0.69),False);
        Mesh.Quad(Vec(X1-Joint,Bottom,A-0.001),Vec(X1-Joint,Top-0.026,A-0.001),
          Vec(X1+Joint,Top-0.026,A-0.001),Vec(X1+Joint,Bottom,A-0.001),
          Shade(Stone,0.58),False);
      end;
      if I mod 2 = 0 then
      begin
        X := (X0+X1)/2;
        Width := 0.048 + 0.057*Random01(Settings.Seed,Index,I+33);
        Mesh.Quad(Vec(X-Width,Top+0.002,A+0.084),Vec(X-Width*0.38,Top+0.002,A+0.22),
          Vec(X+Width,Top+0.002,A+0.203),Vec(X+Width*0.67,Top+0.002,A+0.112),
          Shade(Tone,0.92));
      end;
      X0 := X1;
    end;
  end;
  if Settings.Parts[spFoundation].Enabled then
  begin
    for Side in BothSides do
    begin
      X := Side*Half;
      Mesh.Quad(Vec(X,Bottom-0.42,A),Vec(X,Top,A-0.012),Vec(X,Top,B),
        Vec(X,Bottom-0.22,B),Shade(Base,0.81+0.23*Random01(Settings.Seed,Index,131)));
    end;
    Mesh.Quad(Vec(-Half,Bottom-0.31,A+0.010),Vec(-Half,Top-0.032,A+0.010),
      Vec(Half,Top-0.032,A+0.010),Vec(Half,Bottom-0.31,A+0.010),Base);
  end;
  for Side in BothSides do
  begin
    if Settings.Parts[spSideWall].Enabled then
    begin
      X0 := Min(Side*(Half+0.009),Side*(Half+0.26));
      X1 := Max(Side*(Half+0.009),Side*(Half+0.26));
      SideY := Top+0.13;
      Tone := Shade(Wall,0.90+0.14*Random01(Settings.Seed,Index,23+Ord(Side>0)));
      Mesh.Box(Vec(X0,Bottom-0.34,A+0.004),Vec(X1,SideY-0.025,B-0.005),Tone);
      Mesh.Box(Vec(X0-0.014,SideY-0.025,A-0.009),Vec(X1+0.014,SideY+0.023,B-0.004),
        Shade(Tone,1.08));
    end;
    if Settings.Parts[spLandscape].Enabled then
      AddBankStrip(Mesh,Side,Half,Half,EndZ,A,B,Settings.Seed,Index,Green);
  end;
end;

procedure AddRails(var Mesh: TMeshBuilder; Steps, FirstStep, LastStep: Integer;
  Half: Single; Color: Cardinal);
var
  I, Side: Integer;
  X, A, B: Single;
begin
  for Side in BothSides do
  begin
    X := Side*(Half+0.126);
    A := FirstStep*StepDepth;
    B := LastStep*StepDepth;
    Mesh.Tube(Vec(X,FirstStep*StepRise+0.94,A),Vec(X,LastStep*StepRise+0.94,B),
      0.043,0.043,8,Color);
    for I := FirstStep to LastStep-1 do
      if I mod 4 = 0 then
      begin
        A := I*StepDepth;
        Mesh.Tube(Vec(X,I*StepRise-0.11,A),Vec(X,I*StepRise+0.94,A),0.028,0.028,7,
          Shade(Color,0.93));
      end;
    if LastStep = Steps then
    begin
      Mesh.Tube(Vec(X,Steps*StepRise+0.01,B),Vec(X,Steps*StepRise+0.94,B),0.030,0.030,7,Color);
      Mesh.Ellipsoid(Vec(X,Steps*StepRise+0.94,B),Vec(0.046,0.049,0.046),7,4,Color);
    end;
    if FirstStep = 0 then
      Mesh.Ellipsoid(Vec(X,0.94,0),Vec(0.046,0.049,0.046),7,4,Color);
  end;
end;

procedure AddGrass(var Mesh: TMeshBuilder; X, Y, Z, Size: Single;
  Seed, Index: Integer; Color: Cardinal);
var
  I: Integer;
  Angle, DX, DZ, Length, Width, Splay: Single;
  Base, Mid, Tip, V: TVec3;
  Tone: Cardinal;
begin
  for I := 0 to 6 do
  begin
    Angle := I*2.40 + Random01(Seed,Index,91)*2*Pi;
    DX := Cos(Angle);
    DZ := Sin(Angle);
    Length := Size*(0.48+0.75*Random01(Seed,Index,105+I));
    Splay := Size*(0.23+0.61*Random01(Seed,Index,118+I));
    Width := Length*(0.12+0.13*Random01(Seed,Index,132+I));
    Base := Vec(X+DX*Splay*0.13,Y-0.055,Z+DZ*Splay*0.13);
    Mid := Add(Base,Vec(DX*Splay*0.55,Length*0.72,DZ*Splay*0.55));
    Tip := Add(Base,Vec(DX*Splay,Length,DZ*Splay));
    V := Vec(-DZ*Width,0,DX*Width);
    Tone := Shade(Color,0.73+0.41*Random01(Seed,Index,145+I));
    Mesh.Quad(Subtract(Base,V),Add(Base,V),Add(Mid,Scale(V,0.64)),
      Subtract(Mid,Scale(V,0.64)),Tone,False);
    Mesh.Triangle(Subtract(Mid,Scale(V,0.64)),Add(Mid,Scale(V,0.64)),Tip,
      Shade(Tone,1.10),False);
  end;
end;

procedure AddTree(var Mesh: TMeshBuilder; X, Y, Z, Height: Single;
  Seed, Index: Integer; Color: Cardinal);
var
  I, Lobes: Integer;
  Angle, Radius, F, Lean: Single;
  Root, Fork, Tip, Crown: TVec3;
  Bark, Leaf: Cardinal;
begin
  Bark := MixColor($665A47,Color,0.20);
  Lean := (Random01(Seed,Index,207)-0.5)*0.22;
  Root := Vec(X,Y-0.16,Z);
  Fork := Add(Root,Vec(Lean*Height*0.6,Height*0.53,0.025*Height));
  Tip := Add(Root,Vec(Lean*Height,Height*0.86,0.057*Height));
  Mesh.Tube(Add(Root,Vec(0,-0.63,0)),Fork,Height*0.041,Height*0.024,7,Bark);
  Mesh.Tube(Fork,Tip,Height*0.025,Height*0.009,6,Shade(Bark,1.04));
  Leaf := Shade(Color,0.74+0.45*Random01(Seed,Index,231));
  if Random01(Seed,Index,233) < 0.26 then
  begin
    // 常緑樹は濃い樹冠を段違いに重ねる。
    Leaf := MixColor(Leaf,$3E6256,0.35);
    for I := 0 to 2 do
    begin
      F := (0.52+0.15*I)*Height;
      Radius := (0.255-0.049*I)*Height;
      Crown := Add(Root,Vec(Lean*F,F,0));
      Mesh.Tube(Crown,Add(Crown,Vec(Lean*0.05*Height,0.27*Height,0)),
        Radius,0.037*Height,8,Shade(Leaf,0.84+I*0.13));
    end;
  end else
  begin
    Lobes := 4 + Floor(Random01(Seed,Index,228)*3);
    for I := 0 to Lobes-1 do
    begin
      Angle := I*2.40+Random01(Seed,Index,245)*6;
      Radius := (0.12+0.10*Random01(Seed,Index,253+I))*Height;
      F := 0.68+0.22*Random01(Seed,Index,265+I);
      Crown := Add(Root,Vec(Cos(Angle)*Radius+Lean*Height,F*Height,Sin(Angle)*Radius));
      if I < 3 then Mesh.Tube(Fork,Crown,0.018*Height,0.007*Height,5,Bark);
      Radius := Radius * (0.85+0.42*Random01(Seed,Index,281+I));
      Mesh.Ellipsoid(Crown,Vec(Radius*1.13,Radius*0.95,Radius),9,5,
        Shade(Leaf,0.78+0.36*Random01(Seed,Index,297+I)));
    end;
    Mesh.Ellipsoid(Add(Tip,Vec(0,Height*0.08,0)),Vec(Height*0.145,
      Height*0.19,Height*0.155),8,5,Shade(Leaf,1.06));
  end;
end;

function MakeMountains(Seed: Integer; EndZ: Single; BaseColor: Cardinal): TSceneMesh;
const
  Across = 28;
var
  Mesh: TMeshBuilder;
  Layer, I, Side: Integer;
  Distance, Base, Span, HorizonZ, SlopeZ: Single;
  Color, Tone: Cardinal;
  Peak, NextPeak, Slope, NextSlope, Foot, NextFoot: TVec3;

  function Ridge(Index: Integer): TVec3;
  var
    Wave: Single;
  begin
    Wave := 0.55 + 0.23*Sin(Index*0.46+Layer*1.90+Side) +
      0.16*Sin(Index*0.93+Layer*0.88);
    Result := Vec((Index-Across/2)*Span+(Layer mod 2)*Span*0.41,
      Base+31+Distance*(0.06+0.19*Wave+
        0.047*Random01(Seed,Index,310+Layer+Ord(Side>0)*12)),
      HorizonZ+Side*(Distance+Span*(Random01(Seed,Index,351+Layer)-0.5)));
  end;

begin
  Mesh := Default(TMeshBuilder);
  for Side in BothSides do
  begin
    HorizonZ := 0;
    if Side > 0 then HorizonZ := EndZ;
    Base := HorizonZ*(StepRise/StepDepth)-39;
    for Layer := 0 to 2 do
    begin
      Distance := (105+Layer*89);
      Span := Distance*0.145;
      Color := MixColor(BaseColor,$B3C8D2,Layer*0.29);
      SlopeZ := HorizonZ+Side*(Distance*0.66);
      Peak := Ridge(0);
      Slope := Vec(Peak.X,Base+(Peak.Y-Base)*0.42,SlopeZ);
      Foot := Vec(Peak.X,Base-12,SlopeZ-Side*18);
      for I := 0 to Across-1 do
      begin
        NextPeak := Ridge(I+1);
        NextSlope := Vec(NextPeak.X+Span*0.27,
          Base+(NextPeak.Y-Base)*(0.37+0.12*Random01(Seed,I,374)),SlopeZ);
        NextFoot := Vec(NextPeak.X,Base-12,SlopeZ-Side*18);
        Tone := Shade(Color,0.95+0.065*Random01(Seed,I,386+Layer));
        Mesh.Triangle(Peak,NextPeak,Slope,Tone,False);
        Mesh.Triangle(NextPeak,NextSlope,Slope,Shade(Tone,0.97),False);
        Mesh.Quad(Slope,NextSlope,NextFoot,Foot,Shade(Tone,0.97),False);
        Peak := NextPeak;
        Slope := NextSlope;
        Foot := NextFoot;
      end;
    end;
  end;
  Result := Mesh.Finish;
end;

function BuildWorld(const Settings: TWorldSettings): TStepWorld;
var
  Builders: TArray<TMeshBuilder>;
  Lamps: TSceneLamps;
  I, First, Last, Chunk, LastChunk, Side, PairCount, Count: Integer;
  X, Y, Z, EndZ, Top, Half, Outward, Size: Single;
  Green, Gray: Cardinal;

  function FoliageZ(Index, Total, Key: Integer): Single;
  var
    U, Weight: Single;
  begin
    // 各領域に一定割合を割り当て、長い階段では階段区間の比率を上げる。
    U := (Index+Random01(Settings.Seed,Index,Key))/Max(1,Total);
    Weight := EnsureRange(7/(EndZ+17),0.055,0.27);
    if U < Weight then
      Result := -14.5*(1-U/Weight)
    else if U > 1-Weight then
      Result := EndZ+26*(U-(1-Weight))/Weight
    else
      Result := EndZ*(U-Weight)/(1-2*Weight);
  end;

  function At(Z: Single): Integer;
  begin
    if Z < 0 then Exit(0);
    if Z >= EndZ then Exit(LastChunk);
    Result := 1 + Floor(Z/(StepDepth*StepsPerChunk));
  end;

begin
  if Settings.SceneType = stHouse then Exit(BuildHouseWorld(Settings));
  if Settings.SceneType = stSchool then Exit(BuildSchoolWorld(Settings));
  if Settings.SceneType in [stSpiral,stEmergency] then Exit(BuildExteriorStairWorld(Settings));
  if Settings.SceneType = stNeighborhood then
  begin
    Result := BuildNeighborhoodWorld(Settings);
    if Settings.Parts[spDistance].Enabled then
      Result.Mountains := MakeMountains(Settings.Seed,Settings.Steps*StepDepth,
        NeighborhoodColor(Settings,spDistance));
    Exit;
  end;

  Half := Settings.Width/2;
  Result := Default(TStepWorld);
  EndZ := Settings.Steps*StepDepth;
  Top := Settings.Steps*StepRise;
  LastChunk := (Settings.Steps+StepsPerChunk-1) div StepsPerChunk + 1;
  SetLength(Builders,LastChunk+1);
  SetLength(Result.Chunks,LastChunk+1);
  Result.Chunks[0].MinZ := -LowerLength;
  Result.Chunks[0].MaxZ := 0.5;
  Result.Chunks[LastChunk].MinZ := EndZ-0.5;
  Result.Chunks[LastChunk].MaxZ := EndZ+UpperLength;
  AddLanding(Builders[0], Settings, -LowerLength, 0, 0, False);
  AddLanding(Builders[LastChunk], Settings, EndZ, EndZ+UpperLength, Top, True);
  for Chunk := 1 to LastChunk-1 do
  begin
    First := (Chunk-1)*StepsPerChunk;
    Last := Min(Chunk*StepsPerChunk,Settings.Steps);
    Result.Chunks[Chunk].MinZ := First*StepDepth;
    Result.Chunks[Chunk].MaxZ := Last*StepDepth;
    for I := First to Last-1 do AddStep(Builders[Chunk],Settings,I);
    if Settings.Parts[spRail].Enabled then
      AddRails(Builders[Chunk],Settings.Steps,First,Last,Half,Settings.Parts[spRail].Color);
  end;

  if Settings.Parts[spLandscape].Enabled then
  begin
    Green := Settings.Parts[spLandscape].Color;
    for I := 0 to Settings.GrassCount-1 do
    begin
      Side := BothSides[I mod 2];
      Z := FoliageZ(I,Settings.GrassCount,410);
      Outward := 0.32+9.2*Sqr(Random01(Settings.Seed,I,411));
      X := Side*(PavedHalfWidth(Half,Z,EndZ)+Outward);
      Y := BankY(Z,EndZ,Outward);
      Size := 0.19+0.38*Sqr(Random01(Settings.Seed,I,412));
      AddGrass(Builders[At(Z)],X,Y,Z,Size,Settings.Seed,I,Shade(Green,1.15));
    end;
    for I := 0 to Settings.TreeCount-1 do
    begin
      Side := BothSides[I mod 2];
      Z := FoliageZ(I,Settings.TreeCount,440);
      Outward := 1.58 + 11.2*Sqr(Random01(Settings.Seed,I,441));
      X := Side*(PavedHalfWidth(Half,Z,EndZ)+Outward);
      Y := BankY(Z,EndZ,Outward);
      Size := 2.9+4.8*Random01(Settings.Seed,I,443);
      AddTree(Builders[At(Z)],X,Y,Z,Size,Settings.Seed,I,Green);
    end;
    Gray := MixColor(Green,$7E7A70,0.66);
    for I := 0 to Min(119,Settings.Steps*3)-1 do
    begin
      Side := BothSides[I mod 2];
      Z := EndZ*Random01(Settings.Seed,I,481);
      Outward := 0.43+4.1*Sqr(Random01(Settings.Seed,I,482));
      X := Side*(Half+Outward);
      Y := BankY(Z,EndZ,Outward);
      Size := 0.10+0.38*Random01(Settings.Seed,I,483);
      Builders[At(Z)].Ellipsoid(Vec(X,Y,Z),Vec(Size*1.37,Size*0.57,Size),6,4,
        Shade(Gray,0.78+0.26*Random01(Settings.Seed,I,484)));
    end;
  end;
  Lamps := nil;
  if Settings.Parts[spLight].Enabled then Lamps := TSceneLamps.Create;
  try
    if Lamps <> nil then
    begin
      Count := Min(Settings.LanternCount,2*Max(1,Floor(EndZ/0.88)));
      PairCount := (Count+1) div 2;
      for I := 0 to Count-1 do
      begin
        Side := BothSides[I mod 2];
        Z := EndZ*((I div 2)+0.50+(Random01(Settings.Seed,I,518)-0.5)*0.29)/PairCount;
        X := Side*(Half+0.60+Random01(Settings.Seed,I,519)*0.22);
        Y := BankY(Z,EndZ,Abs(X)-Half);
        Size := 0.81+0.33*Random01(Settings.Seed,I,520);
        AddLantern(Builders[At(Z)],X,Y,Z,Size,Settings.Parts[spLight].Color,Lamps);
      end;
    end;
    if Settings.Parts[spShrine].Enabled then
      AddShrine(Builders[LastChunk],Top,EndZ+14.0,Settings.Parts[spShrine].Color,Lamps);
    if Settings.Parts[spDogs].Enabled then
      for Side in BothSides do
        AddGuardian(Builders[0],Side*(Half+0.64),-3.58,Side,Settings.Parts[spDogs].Color);
    if Settings.Parts[spGate].Enabled then
      AddGate(Builders[0],Half,-2.45,Settings.Parts[spGate].Color);
    if Settings.Parts[spDistance].Enabled then
      Result.Mountains := MakeMountains(Settings.Seed,EndZ,Settings.Parts[spDistance].Color);
    for Chunk := 0 to LastChunk do
      with Result.Chunks[Chunk] do
      begin
        Mesh := Builders[Chunk].Finish;
        // 樹冠などが区画境界を越えても、隣の区画の灯りを拾う。
        BakeLampLight(Mesh,Lamps,MinZ-4,MaxZ+4);
      end;
  finally
    Lamps.Free;
  end;
end;

end.

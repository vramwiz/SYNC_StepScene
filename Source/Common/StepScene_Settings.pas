unit StepScene_Settings;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// メートル単位の情景設定とカメラの経路。距離から一意に視点を決める。

interface

uses Motion_Gaze;

type
  TScenePart = (spGround, spFoundation, spRail, spSideWall, spCeiling, spLight,
    spLandscape, spDistance, spShrine, spDogs, spGate);
  TSceneType = (stShrine, stHouse, stSchool, stNeighborhood, stSpiral, stEmergency);
  TStepDirection = (sdUp, sdDown, sdDownView);
  TWalkSide = (wsLeft, wsRight);
  TGait = (sgWalk, sgRun);
  TPartStyle = record
    Enabled: Boolean;
    Color: Cardinal; // $RRGGBB
  end;
  TWorldSettings = record
    SceneType: TSceneType;
    Steps, Seed, GrassCount, TreeCount, LanternCount: Integer;
    Width: Single;
    Parts: array[TScenePart] of TPartStyle;
    function SameAs(const Other: TWorldSettings): Boolean;
  end;
  TStepSettings = record
    World: TWorldSettings;
    EyeHeight, EyeX, VanishingX, VanishingY, BobStrength, StartOffset: Double;
    Gaze: TGazeOffset;
    Direction: TStepDirection;
    WalkSide: TWalkSide;
    Gait: TGait;
    Hour: Double;
    Sky: Boolean;
    SkyColor: Cardinal;
  end;
  TStepPose = record
    X, Y, Z, VanishingX, VanishingY: Double;
    ForwardX, ForwardZ: Double;
  end;

const
  StepDepth = 0.31;
  StepRise = 0.18;
  SchoolStepsPerFlight = 12;
  SchoolStepDepth = 0.29;
  SchoolStepRise = 0.185;
  SchoolRun = SchoolStepDepth*SchoolStepsPerFlight;
  SchoolFloorRise = SchoolStepRise*SchoolStepsPerFlight;
  SchoolCenterGap = 0.28;
  SchoolApproach = 1.45;
  SchoolDefaultWidth = 1.85;
  SpiralInnerRadius = 0.23;
  SpiralWallZ = 3.62;
  SpiralWallGap = 0.045;
  SpiralFloorHeight = 3.10;
  SpiralStepsPerFloor = 18;
  SpiralDefaultSteps = SpiralStepsPerFloor;
  SpiralMinSteps = 16;
  SpiralMaxSteps = 10*SpiralStepsPerFloor;
  SpiralDefaultWidth = 1.28;
  EmergencyStepsPerFlight = 9;
  EmergencyStepsPerFloor = 2*EmergencyStepsPerFlight;
  EmergencyDefaultSteps = 36;
  EmergencyMaxSteps = 10*EmergencyStepsPerFloor;
  EmergencyStepDepth = 0.29;
  EmergencyRun = EmergencyStepDepth*EmergencyStepsPerFlight;
  EmergencyLaneGap = 0.22;
  EmergencyWallGap = 0.93;
  EmergencyDoorTurn = 0.46;
  EmergencyDoorStep = 0.12;
  LowerApproach: array[TSceneType] of Double = (6.6, 1.65, SchoolApproach, 5.4, 4.55, 4.15);
  UpperApproach: array[TSceneType] of Double = (5.10, 1.60, SchoolApproach, 3.8, 0.28, Pi*EmergencyDoorTurn/2);
  SpeedDefault = 100;
  SpeedMax = 300;
  DefaultHour = 12.0;
  DefaultSky = $ADCBE0;
  // 共通パーツから固有パーツの順。天井は神社の階段区間にはない。
  DefaultColors: array[TScenePart] of Cardinal = (
    $9C978A, $716D65, $A3463D, $828078, $AA9B86, $999484,
    $687D4D, $7C9D9D, $81634C, $9A998A, $EBE6DB);
  StepsPerSecond: array[TGait] of Double = (2.1, 4.0);

// 設定値を許容範囲に収める。NaN と無限大には既定値を使用する。
function Limit(Value, Lower, Upper, Fallback: Double): Double;
// 各階段の座標・寸法はメートル。周回数は建物の階高と経路で共通に使う。
function SchoolLaneOffset(Width: Double): Double;
function SpiralAxisZ(Width: Double): Double;
function SpiralTurns(Steps: Integer): Integer;
function SpiralTreadDepth(Steps: Integer; Width: Double): Double;
function EmergencyTurns(Steps: Integer): Integer;
function EmergencyLaneOffset(Width: Double): Double;
function EmergencyCenterZ(Width: Double): Double;
// 指定した種類の全経路を、接近と到着後の区間を含むメートルで返す。
function RouteLength(Steps: Integer; SceneType: TSceneType = stShrine;
  Width: Double = SchoolDefaultWidth): Double;
// Travel は開始オフセットと速度履歴を反映した進行距離（m）。
// 経路と足運びを距離から評価し、再生順に依存せずカメラの位置と向きを返す。
function StepPose(const Settings: TStepSettings; Travel: Double): TStepPose;

implementation

uses System.Math;

const
  DescentLookDown: array[TSceneType] of Double = (50.0, 68.0, 54.0, 54.0, 61.0, 57.0); // 画面高さに対する補正
  HouseLandingLookDown = 18.0;
  SchoolHallLookDown = 15.0;
  DescentLookRelease: array[TSceneType] of Double = (3.2, 1.4, 0.60, 2.5, 0.85, 0.85); // 1F で視線を戻す距離
  StrideInSteps: array[TGait] of Double = (1.0, 1.75);

function TWorldSettings.SameAs(const Other: TWorldSettings): Boolean;
var
  Part: TScenePart;
begin
  if (SceneType <> Other.SceneType) or (Steps <> Other.Steps) or
    (Width <> Other.Width) or (Seed <> Other.Seed) or
    (GrassCount <> Other.GrassCount) or (TreeCount <> Other.TreeCount) or
    (LanternCount <> Other.LanternCount) then Exit(False);
  for Part := Low(TScenePart) to High(TScenePart) do
    if (Parts[Part].Enabled <> Other.Parts[Part].Enabled) or
      (Parts[Part].Color <> Other.Parts[Part].Color) then Exit(False);
  Result := True;
end;

function Limit(Value, Lower, Upper, Fallback: Double): Double;
begin
  if IsNan(Value) or IsInfinite(Value) then Exit(Fallback);
  Result := EnsureRange(Value, Lower, Upper);
end;

function SchoolLaneOffset(Width: Double): Double;
begin
  Result := (Width+SchoolCenterGap)/2;
end;

function SpiralAxisZ(Width: Double): Double;
begin
  Result := SpiralWallZ-SpiralWallGap-SpiralInnerRadius-Width;
end;

function SpiralTurns(Steps: Integer): Integer;
begin
  // 18 段を目安に階数を決め、入力された段はすべて使う。
  Result := Max(1,(Steps+SpiralStepsPerFloor div 2) div SpiralStepsPerFloor);
end;

function SpiralTreadDepth(Steps: Integer; Width: Double): Double;
begin
  Result := 2*Pi*SpiralTurns(Steps)*(SpiralInnerRadius+Width/2)/Max(1,Steps);
end;

function EmergencyTurns(Steps: Integer): Integer;
begin
  Result := Max(1,Steps div EmergencyStepsPerFloor);
end;

function EmergencyLaneOffset(Width: Double): Double;
begin
  Result := (Width+EmergencyLaneGap)/2;
end;

function EmergencyCenterZ(Width: Double): Double;
begin
  Result := SpiralWallZ-Width-EmergencyLaneGap/2-EmergencyWallGap;
end;

function RouteLength(Steps: Integer; SceneType: TSceneType; Width: Double): Double;
var
  Flights: Integer;
begin
  if SceneType = stSchool then
  begin
    Flights := Max(1,Steps div SchoolStepsPerFlight);
    Exit(2*SchoolApproach+Flights*SchoolRun+(Flights-1)*Pi*SchoolLaneOffset(Width));
  end;
  if SceneType = stSpiral then
    Exit(SpiralTreadDepth(Steps,Width)*Steps+LowerApproach[SceneType]+UpperApproach[SceneType]);
  if SceneType = stEmergency then
  begin
    Flights := 2*EmergencyTurns(Steps);
    Exit(Flights*EmergencyRun+(Flights-1)*Pi*EmergencyLaneOffset(Width)+
      LowerApproach[SceneType]+UpperApproach[SceneType]);
  end;
  Result := Steps * StepDepth + LowerApproach[SceneType] + UpperApproach[SceneType];
end;

function Smooth(Value: Double): Double;
begin
  Value := EnsureRange(Value, 0.0, 1.0);
  Result := Value * Value * (3 - 2 * Value);
end;

function FootBob(const Settings: TStepSettings; Travel, Depth, Length, OnStairs: Double): Double;
var
  Phase, Ease, Bob: Double;
begin
  Phase := Frac(Travel / (Depth * StrideInSteps[Settings.Gait])) * 2 * Pi;
  Ease := Smooth(Travel / 0.7) * Smooth((Length - Travel) / 0.7);
  if Settings.Gait = sgRun then
    Bob := 0.041 * Sin(Phase) - 0.008 * Cos(2 * Phase)
  else
    Bob := 0.032 * Sin(Phase) - 0.005 * Cos(2 * Phase);
  Result := Bob * Ease * (0.72 + 0.28 * OnStairs) * Settings.BobStrength;
end;

function SchoolPose(const Settings: TStepSettings; Travel: Double): TStepPose;
var
  Flights, Flight, Sign: Integer;
  Radius, TurnLength, Cycle, Length, Along, LocalZ, EdgeZ, Angle, LookAngle,
  Fraction, Units, Phase, Rise, OnStairs, HallLook: Double;
begin
  Flights := Max(1,Settings.World.Steps div SchoolStepsPerFlight);
  Radius := SchoolLaneOffset(Settings.World.Width);
  TurnLength := Pi*Radius;
  Cycle := SchoolRun+TurnLength;
  Length := RouteLength(Settings.World.Steps,stSchool,Settings.World.Width);
  Travel := EnsureRange(Travel,0.0,Length);
  Along := Travel;
  if Settings.Direction <> sdUp then Along := Length-Travel;
  Along := Along-SchoolApproach;
  Flight := EnsureRange(Floor(Along/Cycle),0,Flights-1);
  LocalZ := Along-Flight*Cycle;
  Sign := 1;
  EdgeZ := 0;
  if Odd(Flight) then
  begin
    Sign := -1;
    EdgeZ := SchoolRun;
  end;

  Rise := Flight*SchoolFloorRise;
  OnStairs := 0;
  HallLook := 0;
  if (LocalZ > SchoolRun) and (Flight < Flights-1) then
  begin
    // 踊り場は一定速度の半円弧。視線は出口へ向かうまで角速度をなめらかに変える。
    Fraction := EnsureRange((LocalZ-SchoolRun)/TurnLength,0.0,1.0);
    Angle := Pi*Fraction;
    LookAngle := Pi*Smooth(Fraction);
    Result.X := -Sign*Radius*Cos(Angle);
    Result.Z := EdgeZ+Sign*(SchoolRun+Radius*Sin(Angle));
    Result.ForwardX := Sign*Sin(LookAngle);
    Result.ForwardZ := Sign*Cos(LookAngle);
    Rise := Rise+SchoolFloorRise;
    if Odd(Flight) then HallLook := 0.55*SchoolHallLookDown*Sqr(Sin(Angle));
  end else
  begin
    Result.X := -Sign*Radius;
    Result.Z := EdgeZ+Sign*LocalZ;
    Result.ForwardX := 0;
    Result.ForwardZ := Sign;
    Units := EnsureRange(LocalZ/SchoolStepDepth,0.0,Double(SchoolStepsPerFlight));
    Phase := Frac(Units);
    Rise := Rise+(Floor(Units)+0.50*Phase+0.50*Smooth(Phase))*SchoolStepRise;
    OnStairs := Smooth(LocalZ/0.68)*Smooth((SchoolRun-LocalZ)/0.68);
  end;

  if Settings.Direction = sdDownView then
    HallLook := HallLook+SchoolHallLookDown*Smooth(-Along/SchoolApproach)
  else if (Flight = Flights-1) and Odd(Flight) then
    HallLook := SchoolHallLookDown*Smooth((LocalZ-SchoolRun)/SchoolApproach);
  Result.VanishingY := Settings.VanishingY-HallLook;
  if Settings.Direction = sdDownView then
  begin
    Result.ForwardX := -Result.ForwardX;
    Result.ForwardZ := -Result.ForwardZ;
    Result.VanishingY := Result.VanishingY-DescentLookDown[stSchool]*OnStairs;
  end;
  Result.X := Result.X+Settings.EyeX*Result.ForwardZ;
  Result.Z := Result.Z-Settings.EyeX*Result.ForwardX;
  Result.VanishingX := Settings.VanishingX;
  // 逆再生では上りと同じ距離位相に揃える。
  if Settings.Direction = sdDown then Travel := Length-Travel;
  Result.Y := Rise+Settings.EyeHeight+FootBob(Settings,Travel,SchoolStepDepth,Length,OnStairs);
end;

procedure SpiralPlanPoint(Along, Arc, Sweep, Radius: Double; out X, Z: Double);
var
  Angle: Double;
begin
  if Along <= 0 then
  begin
    X := Radius;
    Z := Along;
  end else if Along >= Arc then
  begin
    X := Radius;
    Z := Along-Arc;
  end else
  begin
    Angle := Sweep*Along/Arc;
    X := Radius*Cos(Angle);
    Z := Radius*Sin(Angle);
  end;
end;

function SpiralPose(const Settings: TStepSettings; Travel: Double): TStepPose;
var
  Radius, EyeRadius, Arc, Depth, Length, Along, MoveSign, OnStairs, Units, Phase, Rise,
  X, Z, NextX, NextZ, AimLength, DownLook, Sweep, Top: Double;
  Turns: Integer;
begin
  Radius := SpiralInnerRadius+Settings.World.Width/2;
  Turns := SpiralTurns(Settings.World.Steps);
  Sweep := 2*Pi*Turns;
  Top := Turns*SpiralFloorHeight;
  Depth := SpiralTreadDepth(Settings.World.Steps,Settings.World.Width);
  Arc := Radius*Sweep;
  Length := RouteLength(Settings.World.Steps,stSpiral,Settings.World.Width);
  Travel := EnsureRange(Travel,0.0,Length);
  if Settings.Direction <> sdUp then Travel := Length-Travel;
  Along := Travel-LowerApproach[stSpiral];

  MoveSign := 1;
  if Settings.Direction = sdDownView then MoveSign := -1;
  EyeRadius := Radius+EnsureRange(MoveSign*Settings.EyeX,
    0.28-Settings.World.Width/2,Settings.World.Width/2-0.28);
  SpiralPlanPoint(Along,Arc,Sweep,EyeRadius,Result.X,Result.Z);
  Result.Z := Result.Z+SpiralAxisZ(Settings.World.Width);
  SpiralPlanPoint(Along,Arc,Sweep,Radius,X,Z);
  // 接線に沿って進み、二段ほど先へ緩やかに視線を送る。
  SpiralPlanPoint(Along+MoveSign*2.15*Depth,Arc,Sweep,Radius,NextX,NextZ);
  AimLength := Hypot(NextX-X,NextZ-Z);
  Result.ForwardX := (NextX-X)/AimLength;
  Result.ForwardZ := (NextZ-Z)/AimLength;

  OnStairs := Smooth(Along/0.55)*Smooth((Arc-Along)/0.55);
  Units := EnsureRange(Along/Depth+0.55*OnStairs,0.0,Double(Settings.World.Steps));
  Phase := Frac(Units);
  Rise := (Floor(Units)+0.50*Phase+0.50*Smooth(Phase))*Top/Settings.World.Steps;
  Result.Y := Rise+Settings.EyeHeight+FootBob(Settings,Travel,Depth,Length,OnStairs);
  Result.VanishingX := Settings.VanishingX;
  // 接近時は階段全体、踊り場では扉の誘導灯が画面内に入るよう少し見上げる。
  DownLook := 20*OnStairs-6*Smooth(-Along/LowerApproach[stSpiral])-
    7*Smooth((Along-Arc)/UpperApproach[stSpiral]);
  if Settings.Direction = sdDownView then
    DownLook := DescentLookDown[stSpiral]*Smooth(1+Along/DescentLookRelease[stSpiral])*
      Smooth(1+(Arc-Along)/DescentLookRelease[stSpiral]);
  Result.VanishingY := Settings.VanishingY-DownLook;
end;

function EmergencyPose(const Settings: TStepSettings; Travel: Double): TStepPose;
const
  FlightRise = SpiralFloorHeight/2;
  StepRise = FlightRise/EmergencyStepsPerFlight;
var
  Flights, Flight, Sign: Integer;
  Radius, Bend, Cycle, Length, Along, Local, Edge, U, V, ForwardU, ForwardV,
  Fraction, Angle, LookAngle, Units, Phase, Rise, OnStairs, Offset, LandingLook, ApproachLook: Double;
begin
  Flights := 2*EmergencyTurns(Settings.World.Steps);
  Radius := EmergencyLaneOffset(Settings.World.Width);
  Bend := Pi*Radius;
  Cycle := EmergencyRun+Bend;
  Length := RouteLength(Settings.World.Steps,stEmergency,Settings.World.Width);
  Travel := EnsureRange(Travel,0.0,Length);
  Along := Travel;
  if Settings.Direction <> sdUp then Along := Length-Travel;
  Along := Along-LowerApproach[stEmergency];
  Flight := EnsureRange(Floor(Along/Cycle),0,Flights-1);
  Local := Along-Flight*Cycle;
  Sign := 1-2*Ord(Odd(Flight));
  Edge := EmergencyRun*Ord(Sign<0);
  Rise := Flight*FlightRise;
  OnStairs := 0;
  LandingLook := 0;
  ApproachLook := 0;

  // 折り返しは平らな踊り場を半円で横切る。最上階では扉のある外壁へ向く。
  if Local > EmergencyRun then
  begin
    Rise := Rise+FlightRise;
    if Flight < Flights-1 then
    begin
      Fraction := EnsureRange((Local-EmergencyRun)/Bend,0.0,1.0);
      Angle := Pi*Fraction;
      LookAngle := Pi*Smooth(Fraction);
      U := -Sign*Radius*Cos(Angle);
      V := Edge+Sign*(EmergencyRun+Radius*Sin(Angle));
      ForwardU := Sign*Sin(LookAngle);
      ForwardV := Sign*Cos(LookAngle);
      LandingLook := 25*Sin(Angle);
    end else
    begin
      Fraction := EnsureRange((Local-EmergencyRun)/UpperApproach[stEmergency],0.0,1.0);
      Angle := (Pi/2)*Fraction;
      LookAngle := (Pi/2)*Smooth(Fraction);
      U := Radius+EmergencyDoorStep*(1-Cos(Angle));
      V := -EmergencyDoorTurn*Sin(Angle);
      ForwardU := Sin(LookAngle);
      ForwardV := -Cos(LookAngle);
    end;
  end else
  begin
    U := -Sign*Radius;
    V := Edge+Sign*Local;
    ForwardU := 0;
    ForwardV := Sign;
    Units := EnsureRange(Local/EmergencyStepDepth,0.0,Double(EmergencyStepsPerFlight));
    Phase := Frac(Units);
    Rise := Rise+(Floor(Units)+0.50*Phase+0.50*Smooth(Phase))*StepRise;
    OnStairs := Smooth(Local/0.58)*Smooth((EmergencyRun-Local)/0.58);
    if Local < 0 then
    begin
      ApproachLook := Smooth(-Local/LowerApproach[stEmergency]);
      U := U-0.95*ApproachLook;
      ForwardU := 0.21*ApproachLook;
      ForwardV := Sqrt(1-Sqr(ForwardU));
    end;
  end;

  Result.ForwardX := -ForwardV;
  Result.ForwardZ := ForwardU;
  if Settings.Direction = sdDownView then
  begin
    Result.ForwardX := -Result.ForwardX;
    Result.ForwardZ := -Result.ForwardZ;
  end else
    Travel := Along+LowerApproach[stEmergency];

  Offset := EnsureRange(Settings.EyeX,0.18-Settings.World.Width/2,Settings.World.Width/2-0.18);
  Result.X := EmergencyRun/2-V+Offset*Result.ForwardZ;
  Result.Z := EmergencyCenterZ(Settings.World.Width)+U-Offset*Result.ForwardX;
  Result.Y := Rise+Settings.EyeHeight+FootBob(Settings,Travel,EmergencyStepDepth,Length,OnStairs);
  Result.VanishingX := Settings.VanishingX;
  Result.VanishingY := Settings.VanishingY-19*OnStairs-LandingLook+12*ApproachLook;
  if Settings.Direction = sdDownView then
    Result.VanishingY := Settings.VanishingY-DescentLookDown[stEmergency]*OnStairs-LandingLook;
end;

function StepPose(const Settings: TStepSettings; Travel: Double): TStepPose;
var
  Length, EndZ, Units, Phase, Rise, OnStairs, LookWeight, SideSign, HalfWidth: Double;
  SceneType: TSceneType;
begin
  SceneType := Settings.World.SceneType;
  if SceneType = stSchool then Exit(SchoolPose(Settings,Travel));
  if SceneType = stSpiral then Exit(SpiralPose(Settings,Travel));
  if SceneType = stEmergency then Exit(EmergencyPose(Settings,Travel));
  Length := RouteLength(Settings.World.Steps,SceneType);
  EndZ := Settings.World.Steps * StepDepth;
  Travel := EnsureRange(Travel, 0.0, Length);
  // 上りと同じ視点を終点から評価し、移動と足運びの位相を逆順にたどる。
  if Settings.Direction = sdDown then Travel := Length - Travel;

  Result.ForwardX := 0;
  Result.ForwardZ := 1;
  Result.Z := -LowerApproach[SceneType] + Travel;
  if Settings.Direction = sdDownView then
  begin
    Result.ForwardZ := -1;
    Result.Z := EndZ + UpperApproach[SceneType] - Travel;
  end;
  Result.X := Settings.EyeX * Result.ForwardZ;
  if SceneType = stNeighborhood then
  begin
    // 路線の左右は上り方向を基準とし、下り視点でも同じ側を通る。
    SideSign := -1;
    if Settings.WalkSide = wsRight then SideSign := 1;
    HalfWidth := Settings.World.Width/2;
    Result.X := SideSign*EnsureRange(HalfWidth/2+SideSign*Result.X,0.22,HalfWidth-0.22);
  end;
  Result.VanishingX := Settings.VanishingX;
  Result.VanishingY := Settings.VanishingY;
  // 下り視点は石段を向き、1F に着いてから左右の通路へ視野を広げる。
  if Settings.Direction = sdDownView then
  begin
    LookWeight := Smooth(1 + Result.Z / DescentLookRelease[SceneType]);
    Result.VanishingY := Result.VanishingY - DescentLookDown[SceneType] * LookWeight;
    if SceneType = stHouse then
      Result.VanishingY := Result.VanishingY - HouseLandingLookDown * (1-LookWeight);
  end else if SceneType = stHouse then
    Result.VanishingY := Result.VanishingY -
      HouseLandingLookDown * Smooth((Result.Z-EndZ)/UpperApproach[SceneType]);

  // 接地の高さは段の境目に向けて滑らかに移す。上下動の位相も距離から求める。
  Units := EnsureRange(Result.Z / StepDepth + 0.65, 0.0, Double(Settings.World.Steps));
  Phase := Frac(Units);
  Rise := (Floor(Units) + (0.50 * Phase + 0.50 * Smooth(Phase))) * StepRise;
  OnStairs := Smooth((Result.Z + 0.35) / 0.7) * Smooth((EndZ + 0.35 - Result.Z) / 0.7);
  Result.Y := Rise + Settings.EyeHeight + FootBob(Settings,Travel,StepDepth,Length,OnStairs);
end;

end.

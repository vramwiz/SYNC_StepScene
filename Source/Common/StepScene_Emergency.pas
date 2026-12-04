unit StepScene_Emergency;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 外壁に取り付ける二列の鉄製折り返し階段。

interface

uses StepScene_Settings, StepScene_Mesh;

// 設定された幅と階数から鉄製階段を作り、呼出側のメッシュに追加する。
// 位置はメートル、色は $RRGGBB。外壁と通路は呼出側で配置する。
procedure AddEmergencyStair(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  Metal, Rail, Support: Cardinal);

implementation

uses System.Math;

const
  RailHeight = 0.98;
  FlightRise = SpiralFloorHeight/2;
  StepRise = FlightRise/EmergencyStepsPerFlight;
  TreadThickness = 0.062;

type
  TEmergencyLayout = record
    CenterZ, Lane, Width, Outer, LandingDepth: Double;
    Metal, Rail, Support, Nose: Cardinal;
    GroundOn, RailOn, SupportOn: Boolean;
    function P(U, Y, V: Double): TVec3; inline;
    procedure Box(var Mesh: TMeshBuilder; U0, U1, Y0, Y1, V0, V1: Double;
      Color: Cardinal); inline;
  end;

function TEmergencyLayout.P(U, Y, V: Double): TVec3;
begin
  Result := Vec(EmergencyRun/2-V,Y,CenterZ+U);
end;

procedure TEmergencyLayout.Box(var Mesh: TMeshBuilder; U0, U1, Y0, Y1, V0, V1: Double;
  Color: Cardinal);
begin
  Mesh.Box(P(U0,Y0,V1),P(U1,Y1,V0),Color);
end;

procedure AddGuard(var Mesh: TMeshBuilder; const Layout: TEmergencyLayout;
  U0, V0, U1, V1, Y: Double);
var
  I, Segments: Integer;
  U, V: Double;
begin
  Mesh.Tube(Layout.P(U0,Y+RailHeight,V0),Layout.P(U1,Y+RailHeight,V1),0.032,0.032,9,Layout.Rail);
  Mesh.Tube(Layout.P(U0,Y+0.18,V0),Layout.P(U1,Y+0.18,V1),0.018,0.018,7,Shade(Layout.Rail,0.83));
  Segments := Max(1,Ceil(Hypot(U1-U0,V1-V0)/0.23));
  for I := 0 to Segments do
  begin
    U := U0+(U1-U0)*I/Segments;
    V := V0+(V1-V0)*I/Segments;
    Mesh.Tube(Layout.P(U,Y,V),Layout.P(U,Y+RailHeight,V),0.014,0.014,7,Layout.Rail);
  end;
end;

procedure AddMetalFlight(var Mesh: TMeshBuilder; const Layout: TEmergencyLayout; Flight: Integer);
const
  Sides: array[0..1] of Integer = (-1,1);
var
  I, Side, Sign: Integer;
  U, L, R, V0, V1, A, B, Rise, Y, N: Double;
begin
  Sign := 1-2*Ord(Odd(Flight));
  U := -Sign*Layout.Lane;
  L := U-Layout.Width/2;
  R := U+Layout.Width/2;
  V0 := EmergencyRun*Ord(Sign<0);
  V1 := V0+Sign*EmergencyRun;
  Rise := Flight*FlightRise;
  if Layout.GroundOn then
    for I := 0 to EmergencyStepsPerFlight-1 do
    begin
      A := V0+Sign*I*EmergencyStepDepth;
      B := A+Sign*EmergencyStepDepth;
      Y := Rise+(I+1)*StepRise;
      Layout.Box(Mesh,L,R,Y-TreadThickness,Y,Min(A,B),Max(A,B),Layout.Metal);
      N := A+Sign*0.040;
      Layout.Box(Mesh,L+0.035,R-0.035,Y,Y+0.002,Min(A,N),Max(A,N),Layout.Nose);
    end;
  for Side in Sides do
  begin
    U := -Sign*Layout.Lane+Side*(Layout.Width*0.5-0.027);
    if Layout.SupportOn then
      Mesh.Quad(Layout.P(U,Rise-0.045,V0),Layout.P(U,Rise+FlightRise-0.045,V1),
        Layout.P(U,Rise+FlightRise-0.235,V1),Layout.P(U,Rise-0.235,V0),Layout.Support);
    if Layout.RailOn then
    begin
      Mesh.Tube(Layout.P(U,Rise+RailHeight,V0),Layout.P(U,Rise+FlightRise+RailHeight,V1),
        0.032,0.032,9,Layout.Rail);
      Mesh.Tube(Layout.P(U,Rise+0.20,V0),Layout.P(U,Rise+FlightRise+0.20,V1),
        0.018,0.018,7,Shade(Layout.Rail,0.83));
      for I := 0 to 2*EmergencyStepsPerFlight do
      begin
        A := V0+Sign*I*EmergencyStepDepth/2;
        Y := Rise+I*StepRise/2;
        N := Rise+Min(EmergencyStepsPerFlight,I div 2+1)*StepRise-0.032;
        Mesh.Tube(Layout.P(U,N,A),Layout.P(U,Y+RailHeight,A),0.015,0.015,7,Layout.Rail);
      end;
    end;
  end;
end;

procedure AddLanding(var Mesh: TMeshBuilder; const Layout: TEmergencyLayout; Level: Integer;
  TopLanding: Boolean);
var
  Y, Edge, EndV, U1, UGuard, InnerEdge: Double;
begin
  Y := Level*FlightRise;
  Edge := EmergencyRun*Ord(Odd(Level));
  EndV := Edge+(2*Ord(Odd(Level))-1)*Layout.LandingDepth;
  U1 := Layout.Outer;
  if TopLanding then U1 := SpiralWallZ-Layout.CenterZ;

  if Layout.GroundOn then
    Layout.Box(Mesh,-Layout.Outer,U1,Y-0.13,Y,Min(Edge,EndV),Max(Edge,EndV),Layout.Metal);
  if Layout.SupportOn then
  begin
    Layout.Box(Mesh,-Layout.Outer,U1,Y-0.24,Y-0.13,Min(Edge,EndV)+0.06,Max(Edge,EndV)-0.06,
      Layout.Support);
    if not Odd(Level) then
      Layout.Box(Mesh,Layout.Outer-0.07,SpiralWallZ-Layout.CenterZ,Y-0.25,Y-0.1,EndV+0.24,
        EndV+0.42,Shade(Layout.Support,0.83));
  end;

  if not Layout.RailOn then Exit;
  UGuard := U1-0.03;
  AddGuard(Mesh,Layout,-Layout.Outer+0.03,EndV,UGuard,EndV,Y);
  AddGuard(Mesh,Layout,-Layout.Outer+0.03,EndV,-Layout.Outer+0.03,Edge,Y);
  if TopLanding then
  begin
    InnerEdge := Layout.Lane-Layout.Width/2;
    AddGuard(Mesh,Layout,-Layout.Outer+0.03,Edge,InnerEdge,Edge,Y);
    AddGuard(Mesh,Layout,Layout.Outer-0.027,Edge,UGuard,Edge,Y);
  end else
    AddGuard(Mesh,Layout,UGuard,EndV,UGuard,Edge,Y);
end;

procedure AddEmergencyStair(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  Metal, Rail, Support: Cardinal);
const
  Sides: array[0..1] of Integer = (-1,1);
var
  Layout: TEmergencyLayout;
  I, Side, EndSide, Flights: Integer;
  U, V, Top, PostTop: Double;
begin
  Layout.CenterZ := EmergencyCenterZ(Settings.Width);
  Layout.Lane := EmergencyLaneOffset(Settings.Width);
  Layout.Width := Settings.Width;
  Layout.Outer := Layout.Lane+Layout.Width/2;
  Layout.LandingDepth := Layout.Lane+0.51;
  Layout.Metal := Metal;
  Layout.Rail := Rail;
  Layout.Support := Support;
  Layout.Nose := MixColor(Metal,$E4DEC3,0.58);
  Layout.GroundOn := Settings.Parts[spGround].Enabled;
  Layout.RailOn := Settings.Parts[spRail].Enabled;
  Layout.SupportOn := Settings.Parts[spFoundation].Enabled;
  Flights := 2*EmergencyTurns(Settings.Steps);
  Top := Flights*FlightRise;

  if Layout.SupportOn then
    for Side in Sides do
      for EndSide in Sides do
      begin
        U := Side*(Layout.Outer-0.048);
        V := -Layout.LandingDepth+0.09;
        PostTop := Top-0.13;
        if EndSide>0 then
        begin
          V := EmergencyRun+Layout.LandingDepth-0.09;
          PostTop := PostTop-FlightRise;
        end;
        Layout.Box(Mesh,U-0.045,U+0.045,0,PostTop,V-0.045,V+0.045,Support);
        Layout.Box(Mesh,U-0.123,U+0.123,-0.03,0.065,V-0.12,V+0.12,Shade(Support,0.86));
      end;

  for I := 0 to Flights-1 do
  begin
    AddMetalFlight(Mesh,Layout,I);
    AddLanding(Mesh,Layout,I+1,I+1=Flights);
  end;
end;

end.

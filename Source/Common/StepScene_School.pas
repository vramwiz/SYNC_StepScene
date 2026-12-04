unit StepScene_School;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 二列の階段、踊り場、窓を持つ学校の階段室を組み立てる。

interface

uses StepScene_Settings, StepScene_World;

// 端数を処理済みの段数と片列の幅から、踊り場・廊下を含む区画を描画側へ返す。
function BuildSchoolWorld(const Settings: TWorldSettings): TStepWorld;

implementation

uses System.Math, StepScene_Mesh, StepScene_Lighting;

const
  Headroom = 3.18;
  WainscotHeight = 0.96;
  HallDepth = 5.25;
  HallWing = 4.10;
  LandingThickness = 0.20;
  RailHeight = 0.91;
  Sides: array[0..1] of Integer = (-1,1);
  SchoolColors: array[TScenePart] of Cardinal = (
    $B18D58, $878B8A, $454D50, $F0EFEA, $E7E7E3, $ECE8DA,
    $687D4D, $7C9D9D, $806548, $9A998A, $EBE6DB);

function SchoolColor(const Settings: TWorldSettings; Part: TScenePart): Cardinal;
begin
  Result := Settings.Parts[Part].Color;
  if Result = DefaultColors[Part] then Result := SchoolColors[Part];
end;

function Wainscot(Color: Cardinal): Cardinal;
begin
  Result := MixColor(Shade(Color,0.74),$7C8D97,0.62);
end;

function RailGripColor(Iron: Cardinal): Cardinal;
begin
  if Iron = SchoolColors[spRail] then Exit($B38B54);
  Result := MixColor(Iron,$B99870,0.35);
end;

procedure AddWallBand(var Mesh: TMeshBuilder; X0, Z0, X1, Z1, Low0, Low1,
  High0, High1: Single; Color: Cardinal);
var
  Col, Row, Columns, Rows: Integer;
  U0, U1, Bottom0, Bottom1, Span0, Span1, V0, V1: Single;
  P0, P1, P2, P3: TVec3;
begin
  if (High0 <= Low0) and (High1 <= Low1) then Exit;
  if (X0 = X1) and (Z0 = Z1) then Exit;
  Columns := Max(1,Ceil(Hypot(X1-X0,Z1-Z0)/0.41));
  Rows := Max(1,Ceil(Max(High0-Low0,High1-Low1)/0.36));
  for Col := 0 to Columns-1 do
  begin
    U0 := Col/Columns;
    U1 := (Col+1)/Columns;
    P0 := Vec(X0+U0*(X1-X0),0,Z0+U0*(Z1-Z0));
    P1 := Vec(X0+U1*(X1-X0),0,Z0+U1*(Z1-Z0));
    Bottom0 := Low0+U0*(Low1-Low0);
    Bottom1 := Low0+U1*(Low1-Low0);
    Span0 := High0+U0*(High1-High0)-Bottom0;
    Span1 := High0+U1*(High1-High0)-Bottom1;
    for Row := 0 to Rows-1 do
    begin
      V0 := Row/Rows;
      V1 := (Row+1)/Rows;
      P0.Y := Bottom0+Span0*V0;
      P1.Y := Bottom1+Span1*V0;
      P2 := P1;
      P3 := P0;
      P2.Y := Bottom1+Span1*V1;
      P3.Y := Bottom0+Span0*V1;
      Mesh.Quad(P0,P1,P2,P3,Color,False);
    end;
  end;
end;

procedure AddWallPanel(var Mesh: TMeshBuilder; X0, Z0, X1, Z1, Bottom, Top: Single;
  Color: Cardinal);
begin
  AddWallBand(Mesh,X0,Z0,X1,Z1,Bottom,Bottom,Top,Top,Color);
end;

procedure AddShaftSide(var Mesh: TMeshBuilder; X, FarZ: Single; Flights, Side: Integer;
  Wall: Cardinal);
var
  Section, Flight: Integer;
  Z0, Z1, Floor0, Floor1, Low0, Low1, High0, High1, Roof: Single;

  function FlightHeight(Z: Single; Index: Integer): Single;
  var
    Along: Single;
  begin
    if Index = Flights then Exit(Flights*SchoolFloorRise);
    Along := EnsureRange(Z/SchoolRun,0.0,1.0);
    if Side > 0 then Along := 1-Along;
    Result := (Index+Along)*SchoolFloorRise;
  end;

begin
  // 左右で通る段の順が異なる。各側の腰壁を隣の階段の勾配に沿わせる。
  // 最上段の高さを越えた部分は天井まで同じ上塗り色で閉じる。
  Roof := Flights*SchoolFloorRise+Headroom;
  for Section := 0 to 1 do
  begin
    Z0 := 0;
    Z1 := SchoolRun;
    if Section = 1 then
    begin
      Z0 := SchoolRun;
      Z1 := FarZ;
    end;
    Low0 := -LandingThickness;
    Low1 := Low0;
    Flight := 0;
    if Side > 0 then Flight := -1;
    while Flight <= Flights do
    begin
      Floor0 := Max(Low0,FlightHeight(Z0,Flight));
      Floor1 := Max(Low1,FlightHeight(Z1,Flight));
      High0 := Max(Floor0,FlightHeight(Z0,Flight)+WainscotHeight);
      High1 := Max(Floor1,FlightHeight(Z1,Flight)+WainscotHeight);
      AddWallBand(Mesh,X,Z0,X,Z1,Low0,Low1,Floor0,Floor1,Wall);
      AddWallBand(Mesh,X,Z0,X,Z1,Floor0,Floor1,High0,High1,Wainscot(Wall));
      Low0 := High0;
      Low1 := High1;
      Inc(Flight,2);
    end;
    AddWallBand(Mesh,X,Z0,X,Z1,Low0,Low1,Roof,Roof,Wall);
  end;
end;

procedure AddFloorPanel(var Mesh: TMeshBuilder; X0, X1, Z0, Z1, Y: Single;
  Color: Cardinal; Tiles: Boolean; Underneath: Boolean = False);
var
  I, J, Rows, Cols: Integer;
  A, B, C, D, SeamY, Joint: Single;
  Tone: Cardinal;
begin
  Rows := Max(1,Ceil((Z1-Z0)/0.52));
  Cols := Max(1,Ceil((X1-X0)/0.52));
  SeamY := Y+0.001;
  Joint := 0.007;
  if Underneath then
  begin
    SeamY := Y-0.001;
    Joint := 0.015;
  end;
  for I := 0 to Rows-1 do
  begin
    A := Z0+(Z1-Z0)*I/Rows;
    B := Z0+(Z1-Z0)*(I+1)/Rows;
    for J := 0 to Cols-1 do
    begin
      C := X0+(X1-X0)*J/Cols;
      D := X0+(X1-X0)*(J+1)/Cols;
      Tone := Color;
      if Tiles then Tone := Shade(Color,0.955+0.065*Random01(14,I,J));
      Mesh.Quad(Vec(C,Y,A),Vec(C,Y,B),Vec(D,Y,B),Vec(D,Y,A),Tone,False);
      if Tiles and (J > 0) then
        Mesh.Quad(Vec(C,SeamY,A),Vec(C,SeamY,B),Vec(C+Joint,SeamY,B),
          Vec(C+Joint,SeamY,A),Shade(Tone,0.90),False);
    end;
    if Tiles and (I > 0) then
      Mesh.Quad(Vec(X0,SeamY,A),Vec(X0,SeamY,A+Joint),
        Vec(X1,SeamY,A+Joint),Vec(X1,SeamY,A),Shade(Color,0.90),False);
  end;
end;

procedure AddGuard(var Mesh: TMeshBuilder; const A, B: TVec3; Iron, Cap: Cardinal);
var
  I, Count: Integer;
  P, V: TVec3;
begin
  V := Subtract(B,A);
  Count := Max(1,Ceil(Hypot(V.X,V.Z)/0.235));
  Mesh.Tube(Add(A,Vec(0,RailHeight,0)),Add(B,Vec(0,RailHeight,0)),
    0.046,0.046,8,Cap);
  for I := 0 to Count do
  begin
    P := Add(A,Scale(V,I/Count));
    Mesh.Tube(P,Add(P,Vec(0,RailHeight,0)),0.017,0.017,6,Iron);
  end;
end;

procedure AddFlight(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  Level: Integer; ShellX: Single);
var
  I, Col, Side, Sign: Integer;
  X0, X1, Y, A, B, Along, OuterRailX, InnerRailX, Base, StartZ: Single;
  Tread, Riser, Nose, Concrete, Iron, Cap: Cardinal;

  function P(X, Height, Z: Single): TVec3;
  begin
    Result := Vec(X,Base+Height,StartZ+Sign*Z);
  end;

begin
  Sign := 1;
  StartZ := 0;
  if Odd(Level) then
  begin
    Sign := -1;
    StartZ := SchoolRun;
  end;
  if Sign > 0 then
  begin
    X0 := -Settings.Width-SchoolCenterGap/2;
    X1 := -SchoolCenterGap/2;
  end else
  begin
    X0 := SchoolCenterGap/2;
    X1 := Settings.Width+SchoolCenterGap/2;
  end;
  Base := Level*SchoolFloorRise;
  Tread := SchoolColor(Settings,spGround);
  Riser := MixColor(Tread,$9E7946,0.24);
  Nose := MixColor(Shade(Tread,0.40),$303736,0.84);
  Concrete := SchoolColor(Settings,spFoundation);
  Iron := SchoolColor(Settings,spRail);
  Cap := RailGripColor(Iron);

  if Settings.Parts[spGround].Enabled then
    for I := 0 to SchoolStepsPerFlight-1 do
    begin
      Y := (I+1)*SchoolStepRise;
      A := I*SchoolStepDepth;
      B := (I+1)*SchoolStepDepth;
      for Col := 0 to 4 do
      begin
        Along := X0+(X1-X0)*Col/5;
        OuterRailX := X0+(X1-X0)*(Col+1)/5;
        Mesh.Quad(P(Along,Y,A),P(Along,Y,B),P(OuterRailX,Y,B),P(OuterRailX,Y,A),
          Shade(Tread,0.95+0.08*Random01(Settings.Seed,I,Level+60)),False);
        Mesh.Quad(P(Along,Y-SchoolStepRise,A),P(Along,Y,A),
          P(OuterRailX,Y,A),P(OuterRailX,Y-SchoolStepRise,A),Shade(Riser,0.79),False);
        Mesh.Quad(P(Along,Y+0.001,A+0.016),P(Along,Y+0.001,A+0.054),
          P(OuterRailX,Y+0.001,A+0.054),P(OuterRailX,Y+0.001,A+0.016),Nose,False);
      end;
    end;
  if Settings.Parts[spFoundation].Enabled or Settings.Parts[spCeiling].Enabled then
    for I := 0 to SchoolStepsPerFlight-1 do
    begin
      A := I*SchoolStepDepth;
      B := (I+1)*SchoolStepDepth;
      Y := I*SchoolStepRise;
      if Settings.Parts[spFoundation].Enabled then
        for Side in Sides do
        begin
          Along := X0;
          if Side > 0 then Along := X1;
          Mesh.Quad(P(Along,Y-LandingThickness,A),P(Along,Y+SchoolStepRise,A),
            P(Along,Y+SchoolStepRise,B),P(Along,Y+SchoolStepRise-LandingThickness,B),
            Concrete,False);
        end;
      if Settings.Parts[spCeiling].Enabled then
        Mesh.Quad(P(X0,Y-LandingThickness,A),P(X1,Y-LandingThickness,A),
          P(X1,Y+SchoolStepRise-LandingThickness,B),
          P(X0,Y+SchoolStepRise-LandingThickness,B),Shade(Concrete,0.88),False);
    end;
  if Settings.Parts[spRail].Enabled then
  begin
    InnerRailX := -Sign*(SchoolCenterGap/2+0.035);
    AddGuard(Mesh,P(InnerRailX,0,0),P(InnerRailX,SchoolFloorRise,SchoolRun),Iron,Cap);
    OuterRailX := -Sign*(ShellX-0.075);
    Mesh.Tube(P(OuterRailX,0.86,0.03),P(OuterRailX,SchoolFloorRise+0.86,SchoolRun-0.03),
      0.032,0.032,8,Cap);
    for I := 1 to 3 do
    begin
      Along := SchoolRun*I/4;
      Y := SchoolFloorRise*I/4+0.82;
      Mesh.Tube(P(-Sign*ShellX,Y,Along),P(OuterRailX,Y+0.04,Along),0.018,0.018,6,Iron);
    end;
  end;
end;

procedure AddWindow(var Mesh: TMeshBuilder; X, Z, Y, Half, Top, WindowTop: Single;
  Side: Integer; Wall, Sill: Cardinal);
var
  I: Integer;
  A, B, Lower, Upper, WindowZ: Single;
  Tone: Cardinal;
begin
  Lower := Y+WainscotHeight;
  Upper := Min(Y+WindowTop,Top-0.06);
  WindowZ := Z+Side*0.017;
  AddWallPanel(Mesh,-X,Z,X,Z,Y,Lower,Wainscot(Wall));
  AddWallPanel(Mesh,-X,Z,-Half,Z,Lower,Upper,Wall);
  AddWallPanel(Mesh,Half,Z,X,Z,Lower,Upper,Wall);
  AddWallPanel(Mesh,-X,Z,X,Z,Upper,Top,Wall);
  // 壁面から奥のガラスまで窓枠を回し、斜めから見たときも開口を閉じる。
  AddWallPanel(Mesh,-Half,WindowZ,Half,WindowZ,Lower,Upper,$70797B);
  AddWallPanel(Mesh,-Half,Z,-Half,WindowZ,Lower,Upper,$70797B);
  AddWallPanel(Mesh,Half,Z,Half,WindowZ,Lower,Upper,$70797B);
  Mesh.Quad(Vec(-Half,Upper,Z),Vec(Half,Upper,Z),
    Vec(Half,Upper,WindowZ),Vec(-Half,Upper,WindowZ),$70797B,False);
  Mesh.Quad(Vec(-Half,Lower,WindowZ),Vec(Half,Lower,WindowZ),
    Vec(Half,Lower,Z),Vec(-Half,Lower,Z),$70797B,False);
  WindowZ := Z-Side*0.026;
  for I := 0 to 2 do
  begin
    A := -Half+2*Half*I/3;
    B := -Half+2*Half*(I+1)/3;
    Tone := Shade($E6EEF0,0.965+0.032*(I mod 2));
    AddWallPanel(Mesh,A+0.026,WindowZ,B-0.026,WindowZ,Lower+0.032,Upper-0.034,Tone);
  end;
  AddWallPanel(Mesh,-Half,WindowZ-Side*0.019,Half,WindowZ-Side*0.019,
    Lower+0.41,Lower+0.446,$737B7E);
  Mesh.Box(Vec(-Half-0.045,Lower-0.034,Z-0.074),Vec(Half+0.045,Lower+0.008,Z+0.074),Sill);
end;

procedure AddNoticeBoard(var Mesh: TMeshBuilder; X, Z, Y: Single; Side: Integer; Color: Cardinal);
var
  I: Integer;
  A, B, C, D: Single;
begin
  A := Z-Side*0.57;
  B := Z-Side*1.22;
  AddWallPanel(Mesh,X,A,X,B,Y+0.92,Y+1.57,Color);
  for I := 0 to 2 do
  begin
    C := Z-Side*(0.627+0.189*I);
    D := Z-Side*(0.775+0.189*I);
    AddWallPanel(Mesh,X+0.008,C,X+0.008,D,Y+1.00+0.038*I,Y+1.47-0.033*I,$EFECE0);
    AddWallPanel(Mesh,X+0.014,C,X+0.014,D,Y+1.405-0.033*I,Y+1.45-0.033*I,$8BA69E);
  end;
end;

procedure AddHallDoor(var Mesh: TMeshBuilder; X, Z, Y: Single; Wall, Trim: Cardinal);
var
  L, R: Single;
begin
  L := X-0.49;
  R := X+0.49;
  AddWallPanel(Mesh,L,Z,R,Z,Y,Y+2.26,Shade(Trim,0.86));
  AddWallPanel(Mesh,L+0.045,Z+0.012,R-0.045,Z+0.012,Y+0.03,Y+2.21,
    MixColor(Trim,$9B7B61,0.62));
  AddWallPanel(Mesh,L+0.14,Z+0.022,R-0.14,Z+0.022,Y+1.48,Y+2.08,$A5BBC0);
  AddWallPanel(Mesh,L+0.14,Z+0.031,R-0.14,Z+0.031,Y+1.73,Y+1.763,Trim);
  AddWallPanel(Mesh,R-0.16,Z+0.035,R-0.084,Z+0.035,Y+1.03,Y+1.06,$D1D4C6);
  AddWallPanel(Mesh,L+0.17,Z+0.01,R-0.17,Z+0.01,Y+2.36,Y+2.50,Trim);
  AddWallPanel(Mesh,L+0.21,Z+0.021,R-0.21,Z+0.021,Y+2.39,Y+2.47,Wall);
end;

procedure AddHallLockers(var Mesh: TMeshBuilder; X, Y: Single; Side: Integer; Color: Cardinal);
var
  Slot, Tier: Integer;
  StartZ, A, B, C, FaceX, FrontY: Single;
begin
  StartZ := -HallDepth+0.51;
  FaceX := X-Side*0.31;
  Mesh.Box(Vec(Min(X,FaceX),Y+0.035,StartZ),Vec(Max(X,FaceX),Y+1.62,StartZ+2.70),
    Shade(Color,0.80));
  FaceX := FaceX-Side*0.010;
  for Slot := 0 to 6 do
  begin
    A := StartZ+0.028+Slot*0.38;
    B := A+0.347;
    for Tier := 0 to 2 do
    begin
      FrontY := Y+0.10+Tier*0.495;
      AddWallPanel(Mesh,FaceX,A,FaceX,B,FrontY,FrontY+0.453,
        Shade(Color,0.95+0.035*((Slot+Tier) mod 2)));
      C := FaceX-Side*0.005;
      AddWallPanel(Mesh,C,A+0.060,C,A+0.153,FrontY+0.337,FrontY+0.367,
        Shade(Color,1.18));
      AddWallPanel(Mesh,C,B-0.081,C,B-0.047,FrontY+0.18,FrontY+0.242,
        Shade(Color,0.72));
    end;
  end;
end;

procedure AddFloorHall(var Mesh: TMeshBuilder; const Settings: TWorldSettings; Y, ShellX: Single;
  Lamps: TSceneLamps);
var
  Side, I: Integer;
  HallX, Top, A, B, LightX: Single;
  Wall, Trim, Ceiling, FloorColor: Cardinal;
begin
  HallX := ShellX+HallWing;
  Top := Y+Headroom;
  Wall := Shade(SchoolColor(Settings,spSideWall),0.96);
  Trim := SchoolColor(Settings,spFoundation);
  Ceiling := SchoolColor(Settings,spCeiling);
  FloorColor := MixColor(SchoolColor(Settings,spGround),$AAA28E,0.82);

  if Settings.Parts[spGround].Enabled then
    AddFloorPanel(Mesh,-HallX,HallX,-HallDepth,0,Y,FloorColor,True);
  if Settings.Parts[spCeiling].Enabled then
  begin
    AddFloorPanel(Mesh,-HallX,HallX,-HallDepth,0,Top,Ceiling,True,True);
    if Y > 0 then
      AddFloorPanel(Mesh,-ShellX,ShellX,-0.14,0,Y-LandingThickness,
        Shade(Trim,0.86),False);
  end;
  if Settings.Parts[spSideWall].Enabled then
  begin
    AddWindow(Mesh,HallX,-HallDepth,Y,1.52,Top,2.66,-1,Wall,Trim);
    for Side in Sides do
    begin
      A := Side*HallX;
      B := Side*ShellX;
      AddWallPanel(Mesh,A,-HallDepth,A,0,Y,Y+WainscotHeight,Wainscot(Wall));
      AddWallPanel(Mesh,A,-HallDepth,A,0,Y+WainscotHeight,Top,Shade(Wall,0.90));
      AddWallPanel(Mesh,A,0,B,0,Y,Y+WainscotHeight,Wainscot(Wall));
      AddWallPanel(Mesh,A,0,B,0,Y+WainscotHeight,Top,Shade(Wall,0.93));
      AddHallDoor(Mesh,Side*(ShellX+1.65),-HallDepth+0.005,Y,Wall,Trim);
      if Settings.Parts[spShrine].Enabled then
        AddHallLockers(Mesh,A,Y,Side,MixColor(Trim,$75848B,0.60));

      // 階段室の入口に柱を置き、廊下の両翼を開ける。
      Mesh.Box(Vec(B-0.11,Y,-0.24),Vec(B+0.11,Y+WainscotHeight,0.045),Wainscot(Wall));
      Mesh.Box(Vec(B-0.11,Y+WainscotHeight,-0.24),
        Vec(B+0.11,Top,0.045),Shade(Wall,1.02));
    end;
  end;
  if Lamps <> nil then
    for I := -1 to 1 do
    begin
      LightX := (ShellX+1.27)*I;
      Mesh.Box(Vec(LightX-0.65,Top-0.09,-2.74),Vec(LightX+0.65,Top,-2.52),
        Shade(Trim,0.91));
      Mesh.Emission := 230;
      Mesh.Box(Vec(LightX-0.59,Top-0.116,-2.70),Vec(LightX+0.59,Top-0.085,-2.56),
        SchoolColor(Settings,spLight));
      Mesh.Emission := 0;
      AddSceneLamp(Lamps,Vec(LightX,Y+2.33,-2.63),4.0,0.76);
    end;
end;

procedure AddShaftLevel(var Mesh: TMeshBuilder; const Settings: TWorldSettings;
  Level, Last: Integer; ShellX, FarZ: Single; Lamps: TSceneLamps);
var
  Y, Top, EdgeZ, FaceZ, A, B, PortalTop: Single;
  Wall, Base, Ceiling, Iron: Cardinal;
begin
  Y := Level*SchoolFloorRise;
  Top := Y+SchoolFloorRise;
  if Level = Last then Top := Y+Headroom;
  Wall := Shade(SchoolColor(Settings,spSideWall),0.94);
  Base := SchoolColor(Settings,spFoundation);
  Ceiling := SchoolColor(Settings,spCeiling);
  Iron := SchoolColor(Settings,spRail);
  EdgeZ := 0;
  if Odd(Level) then EdgeZ := SchoolRun;

  if Odd(Level) then
  begin
    if Settings.Parts[spGround].Enabled then
      AddFloorPanel(Mesh,-ShellX,ShellX,SchoolRun,FarZ,Y,
        MixColor(SchoolColor(Settings,spGround),$B7A68C,0.63),True);
    if Settings.Parts[spFoundation].Enabled then
      AddWallPanel(Mesh,-ShellX,SchoolRun,ShellX,SchoolRun,Y-LandingThickness,Y,
        Shade(Base,0.84));
    if Settings.Parts[spCeiling].Enabled then
      AddFloorPanel(Mesh,-ShellX,ShellX,SchoolRun,FarZ,Y-LandingThickness,
        Shade(Base,0.85),False);
    if Lamps <> nil then
    begin
      FaceZ := FarZ-0.045;
      Mesh.Box(Vec(-0.42,Y+2.13,FaceZ-0.052),Vec(0.42,Y+2.21,FaceZ+0.052),
        Shade(Base,0.96));
      Mesh.Emission := 231;
      Mesh.Box(Vec(-0.39,Y+2.10,FaceZ-0.04),Vec(0.39,Y+2.15,FaceZ+0.04),
        SchoolColor(Settings,spLight));
      Mesh.Emission := 0;
      AddSceneLamp(Lamps,Vec(0,Y+1.81,FaceZ-0.30),3.1,0.88);
    end;
  end else
    AddFloorHall(Mesh,Settings,Y,ShellX,Lamps);

  if Settings.Parts[spRail].Enabled then
  begin
    A := -SchoolCenterGap/2;
    B := SchoolCenterGap/2;
    if (Level = 0) or ((Level = Last) and Odd(Level)) then B := ShellX
    else if Level = Last then A := -ShellX;
    AddGuard(Mesh,Vec(A,Y,EdgeZ),Vec(B,Y,EdgeZ),Iron,RailGripColor(Iron));
  end;
  if Settings.Parts[spSideWall].Enabled then
  begin
    if Odd(Level) then
      AddWindow(Mesh,ShellX,FarZ,Y,Min(1.42,ShellX-0.25),Top,2.08,1,Wall,Base)
    else
      AddWallPanel(Mesh,-ShellX,FarZ,ShellX,FarZ,Y,Top,Wall);
    if Level = 0 then
      AddWallPanel(Mesh,-ShellX,FarZ,ShellX,FarZ,-LandingThickness,0,Wall);

    // 階段室と廊下の境は天井より下を開口にする。
    PortalTop := (Level div 2 * 2)*SchoolFloorRise+Headroom;
    AddWallPanel(Mesh,-ShellX,0,ShellX,0,Max(Y,PortalTop),Top,Shade(Wall,0.93));
    if Odd(Level) and Settings.Parts[spShrine].Enabled then
      AddNoticeBoard(Mesh,-ShellX+0.012,FarZ,Y,1,SchoolColor(Settings,spShrine));
  end;
  if (Level = Last) and Settings.Parts[spCeiling].Enabled then
    AddFloorPanel(Mesh,-ShellX,ShellX,0,FarZ,Top,Ceiling,False);
end;

function BuildSchoolWorld(const Settings: TWorldSettings): TStepWorld;
var
  Mesh: TMeshBuilder;
  Lamps: TSceneLamps;
  Flights, Level, Side: Integer;
  ShellX, FarZ: Single;
  Wall: Cardinal;
begin
  Result := Default(TStepWorld);
  Flights := Max(1,Settings.Steps div SchoolStepsPerFlight);
  ShellX := Settings.Width+SchoolCenterGap/2;
  FarZ := SchoolRun+SchoolLaneOffset(Settings.Width)+1.26;
  SetLength(Result.Chunks,Flights+2);
  Lamps := nil;
  if Settings.Parts[spLight].Enabled then Lamps := TSceneLamps.Create;
  try
    for Level := 0 to Flights do
    begin
      Mesh := Default(TMeshBuilder);
      AddShaftLevel(Mesh,Settings,Level,Flights,ShellX,FarZ,Lamps);
      if Level < Flights then AddFlight(Mesh,Settings,Level,ShellX);
      if (Level = 0) and Settings.Parts[spGround].Enabled then
        AddFloorPanel(Mesh,-ShellX,ShellX,0,FarZ,-LandingThickness,
          Shade(SchoolColor(Settings,spFoundation),0.73),True);
      Result.Chunks[Level].MinZ := -HallDepth;
      Result.Chunks[Level].MaxZ := FarZ;
      Result.Chunks[Level].Mesh := Mesh.Finish;
    end;
    if Settings.Parts[spSideWall].Enabled then
    begin
      Wall := Shade(SchoolColor(Settings,spSideWall),0.94);
      for Side in Sides do AddShaftSide(Mesh,Side*ShellX,FarZ,Flights,Side,Wall);
      Result.Chunks[Flights+1].MaxZ := FarZ;
      Result.Chunks[Flights+1].Mesh := Mesh.Finish;
    end;
    for Level := 0 to High(Result.Chunks) do
      with Result.Chunks[Level] do BakeLampLight(Mesh,Lamps,MinZ,MaxZ);
  finally
    Lamps.Free;
  end;
end;

end.

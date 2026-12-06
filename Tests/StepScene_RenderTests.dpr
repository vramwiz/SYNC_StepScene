program StepScene_RenderTests;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 本番 AUF2 を読み込み、AviUtl2 の登録と画像出力を検証する。

{$APPTYPE CONSOLE}
{$POINTERMATH ON}

uses
  System.SysUtils, System.Math, System.Diagnostics, Winapi.Windows, Vcl.Imaging.pngimage,
  AviUtl2FilterTypes in '..\Source\Lib\AviUtl2FilterTypes.pas',
  Motion_Gaze in '..\Source\Common\Motion_Gaze.pas',
  StepScene_Settings in '..\Source\Common\StepScene_Settings.pas';

type
  TInitialize = function(Version: Cardinal): Byte; cdecl;
  TGetTable = function: PFILTER_PLUGIN_TABLE; cdecl;
  TRequired = function: Cardinal; cdecl;
  TUninitialize = procedure; cdecl;
  TPixels = TArray<TPIXEL_RGBA>;
  TTrackMode = (tmUnavailable, tmConstant, tmSections, tmLinear, tmOther);
  THeader = record
    ItemType, Name: PWideChar;
  end;
  PHeader = ^THeader;
  PSelectOption = ^TFILTER_ITEM_SELECT_ITEM;

const
  First = 700;
  FramesPerSecond = 30;
  PartNames: array[0..10] of string =
    ('床・地面','土台','手すり','側壁','天井','照明','周辺景観','遠景',
    '構造物1','構造物2','構造物3');

var
  Table: PFILTER_PLUGIN_TABLE;
  Video: TFILTER_PROC_VIDEO;
  Obj: TOBJECT_INFO;
  Scene: TSCENE_INFO;
  Edit: TEDIT_SECTION;
  Picture: TPixels;
  Calls, Samples, OutputWidth, OutputHeight: Integer;
  ImageDirectory: string;
  TrackMode: TTrackMode;

procedure Check(Value: Boolean; const MessageText: string);
begin
  if not Value then raise Exception.Create(MessageText);
end;

function Item(const Name, Kind: string): Pointer;
var
  Items: PPointer;
begin
  Items := PPointer(Table^.Items);
  while Items^ <> nil do
  begin
    if (PHeader(Items^)^.Name = Name) and (PHeader(Items^)^.ItemType = Kind) then Exit(Items^);
    Inc(Items);
  end;
  raise Exception.Create('Missing control: '+Name);
end;

procedure Track(const Name: string; Value: Double);
begin
  PFILTER_ITEM_TRACK(Item(Name,'track'))^.Value := Value;
end;

procedure Choose(const Name: string; Value: Integer);
begin
  PFILTER_ITEM_SELECT(Item(Name,'select'))^.Value := Value;
end;

procedure Toggle(const Name: string; Value: Boolean);
begin
  PFILTER_ITEM_CHECK(Item(Name,'check'))^.Value := Ord(Value);
end;

procedure Capture(Pixels: PPIXEL_RGBA; W, H: Integer); cdecl;
begin
  Inc(Calls);
  OutputWidth := W;
  OutputHeight := H;
  SetLength(Picture,W*H);
  Move(Pixels^,Picture[0],Length(Picture)*SizeOf(TPIXEL_RGBA));
end;

function Draw(Time: Double): TPixels;
var
  OldCalls: Integer;
begin
  Obj.Time := Time;
  Obj.Frame := Floor(Time*FramesPerSecond);
  OldCalls := Calls;
  Check(Table^.Func_Proc_Video(@Video) = 1,Format('Render failed at %f',[Time]));
  Check((Calls = OldCalls+1) and (OutputWidth = Scene.Width) and
    (OutputHeight = Scene.Height),'Invalid RGBA output');
  Result := Copy(Picture);
end;

function Same(const A, B: TPixels): Boolean;
begin
  Result := (Length(A) = Length(B)) and CompareMem(@A[0],@B[0],Length(A)*SizeOf(TPIXEL_RGBA));
end;

function SectionCount(Handle: Pointer): Integer; cdecl;
begin
  Result := 3;
end;

function SectionFrame(Handle: Pointer; Index: Integer): Integer; cdecl;
begin
  Result := First+Index*60;
end;

function GetTrackInfo(Handle: Pointer; Name: PWideChar; Info: PTrackInfo;
  InfoSize: Integer): Boolean; cdecl;
begin
  Result := (Name = '速度') and (InfoSize = SizeOf(TTrackInfo));
  if not Result then Exit;
  Info^ := Default(TTrackInfo);
  case TrackMode of
    tmConstant: Info^.Mode := '';
    tmSections: Info^.Mode := '瞬間移動';
    tmLinear: Info^.Mode := '直線移動';
    tmOther: Info^.Mode := 'その他';
  end;
end;

function GetSpeed(Handle: Pointer; Name: PWideChar; Frame: Double; V: PDouble): Boolean; cdecl;
var
  F: Double;
begin
  Inc(Samples);
  F := Frame-First;
  Result := (Name = '速度') and (F >= 0) and (F <= 30000);
  if not Result then Exit;
  case TrackMode of
    tmConstant: V^ := 100;
    tmSections:
      if F < 60 then V^ := 100
      else if F < 120 then V^ := 0
      else V^ := 200;
    tmLinear: V^ := 100+F*0.5;
    tmOther: V^ := Sqr(F/12);
    else Result := False;
  end;
end;

procedure SetMode(Mode: TTrackMode);
begin
  TrackMode := Mode;
  if Mode = tmUnavailable then Video.Edit := nil
  else Video.Edit := @Edit;
end;

procedure SavePNG(const Name: string);
var
  PNG: TPngImage;
  X,Y,I: Integer;
  Row,Alpha: PByte;
begin
  if ImageDirectory = '' then Exit;
  PNG := TPngImage.CreateBlank(COLOR_RGBALPHA,8,OutputWidth,OutputHeight);
  try
    for Y := 0 to OutputHeight-1 do
    begin
      Row := PNG.Scanline[Y];
      Alpha := @PNG.AlphaScanline[Y]^[0];
      for X := 0 to OutputWidth-1 do
      begin
        I := Y*OutputWidth+X;
        Row[X*3] := Picture[I].B;
        Row[X*3+1] := Picture[I].G;
        Row[X*3+2] := Picture[I].R;
        Alpha[X] := Picture[I].A;
      end;
    end;
    PNG.SaveToFile(ImageDirectory+Name+'.png');
  finally
    PNG.Free;
  end;
end;

procedure CheckLookAround;
var
  SceneType: TSceneType;
  Direction: TStepDirection;
  Facing, Moving, Horizontal, Vertical: TPixels;
  Context: string;
  Gaze: TGazeOffset;
  I: Integer;
begin
  Check(SameValue(PFILTER_ITEM_TRACK(Item('見渡し角度X','track'))^.Value,DefaultGazeX) and
    SameValue(PFILTER_ITEM_TRACK(Item('見渡し角度Y','track'))^.Value,DefaultGazeY) and
    SameValue(PFILTER_ITEM_TRACK(Item('見渡し周期','track'))^.Value,DefaultGazePeriod),
    'Look-around defaults are incorrect');

  for I := 0 to 720 do
  begin
    Gaze := EvaluateGaze(I/30,DefaultGazePeriod,MaxGazeAngleX,MaxGazeAngleY);
    Check((Abs(Gaze.Yaw) <= MaxGazeAngleX) and (Abs(Gaze.Pitch) <= MaxGazeAngleY),
      'Look-around angles exceed the configured maxima');
  end;

  Choose('種類',Ord(stNeighborhood));
  SetMode(tmUnavailable);
  Track('速度',0);
  Track('開始オフセット',9);
  Track('消失点X',12);
  Track('消失点Y',9);
  for Direction := Low(TStepDirection) to High(TStepDirection) do
  begin
    Choose('昇降方向',Ord(Direction));
    Facing := Draw(0);
    Moving := Draw(3.5);
    Check(not Same(Facing,Moving),'View stayed fixed while movement was stopped');
    Check(Same(Facing,Draw(2.75*DefaultGazePeriod)),'Gaze did not return to the base direction');
    Check(Same(Moving,Draw(3.5)),'Seeking altered the camera angle');
  end;

  Track('見渡し周期',5);
  Check(not Same(Moving,Draw(3.5)),'The look-around period had no effect');
  Track('見渡し周期',DefaultGazePeriod);
  for SceneType := Low(TSceneType) to High(TSceneType) do
  begin
    Choose('種類',Ord(SceneType));
    for Direction := Low(TStepDirection) to High(TStepDirection) do
    begin
      Choose('昇降方向',Ord(Direction));
      Context := Format(' (scene %d, direction %d)',[Ord(SceneType),Ord(Direction)]);
      Track('見渡し角度X',0);
      Track('見渡し角度Y',0);
      Facing := Draw(0);
      Check(Same(Facing,Draw(0.5)),'With both angles at zero, the camera changed'+Context);
      Track('見渡し角度X',DefaultGazeX);
      Horizontal := Draw(0.5);
      Check(not Same(Facing,Horizontal),'Horizontal gaze had no effect near the start'+Context);
      Track('見渡し角度X',0);
      Track('見渡し角度Y',DefaultGazeY);
      Vertical := Draw(0.5);
      Check(not Same(Facing,Vertical) and not Same(Horizontal,Vertical),
        'Vertical gaze had no distinct effect near the start'+Context);
    end;
  end;

  Track('見渡し角度Y',0);
  Track('消失点X',0);
  Track('消失点Y',5);
  Track('速度',100);
  Track('開始オフセット',0);
  Choose('昇降方向',Ord(sdUp));
  Choose('種類',Ord(stShrine));
  Writeln('PASS: independent look-around axes near the start in all scenes and directions, neutral hold and seeking');
end;

procedure CheckMotion;
var
  A, B, C: TPixels;
begin
  SetMode(tmSections);
  A := Draw(2.0);
  Check(Same(A,Draw(2.75)) and Same(A,Draw(4.0)),'Stop changes position or phase');
  B := Draw(4.5);
  Check(not Same(A,B),'Motion did not resume');
  C := Draw(1.0);
  Check(Same(B,Draw(4.5)) and Same(A,Draw(2.15)) and Same(C,Draw(1.0)),
    'Seeking changes running integral');

  SetMode(tmUnavailable);
  Check(Same(B,Draw(3.0)),'Resumption did not continue from the stop');
  Track('開始オフセット',3);
  Track('速度',0);
  Check(Same(B,Draw(900)),'Zero speed did not hold the offset and bob phase');
  Track('開始オフセット',0);
  Track('速度',100);
  SetMode(tmConstant);
  Samples := 0;
  A := Draw(10);
  Check(Samples = 1,'Constant speed did not use the short path');
  SetMode(tmUnavailable);
  Check(Same(A,Draw(10)),'Constant history disagrees with steady movement');

  SetMode(tmLinear);
  A := Draw(2);
  SetMode(tmUnavailable);
  Check(Same(A,Draw(2.3)),'Linear acceleration moved by the wrong distance');
  SetMode(tmOther);
  A := Draw(2);
  SetMode(tmUnavailable);
  Check(Same(A,Draw(1.0/6)),'Subframe integration of a curved track is incorrect');

  Track('上下動の強さ',0);
  A := Draw(10);
  Track('上下動の強さ',100);
  Check(not Same(A,Draw(10)),'Bob amplitude was ignored');
  Choose('動作',1);
  Check(not Same(A,Draw(10)),'Running used the walking pose');
  Choose('動作',0);
  Writeln('PASS: acceleration, stop/restart, offset, seek, walk/run and bob');
end;

procedure CheckScene;
var
  A, B: TPixels;
  P: TPIXEL_RGBA;
  I, Alpha: Integer;
  Color: PFILTER_ITEM_COLOR;
  PreviousColor: TFILTER_ITEM_COLOR;
begin
  A := Draw(0);
  SavePNG('01-approach');
  for P in A do Check(P.A = 255,'Initial frame must be opaque');
  Track('シード値',77);
  Check(not Same(A,Draw(0)),'Seed did not change the scene');
  Track('シード値',2026);
  Check(Same(A,Draw(0)),'Seed regeneration did not restore the scene');
  Track('草の生成数',0);
  Check(not Same(A,Draw(0)),'Grass count had no effect');
  Track('草の生成数',286);
  Track('樹木の生成数',0);
  Check(not Same(A,Draw(0)),'Tree count had no effect');
  Track('樹木の生成数',92);
  Track('石灯籠の生成数',0);
  Check(not Same(A,Draw(0)),'Stone lantern count had no effect');
  Track('石灯籠の生成数',10);

  Toggle('背景',False);
  B := Draw(0);
  SavePNG('02-transparent');
  Alpha := 0;
  for I := 0 to High(B) do
    if B[I].A = 0 then Inc(Alpha)
    else Check((B[I].A = 255) and CompareMem(@A[I],@B[I],SizeOf(TPIXEL_RGBA)),
      'Background toggle changed the foreground');
  Check((Alpha > 0) and (Alpha < Length(B)),'Transparent background or foreground is missing');
  Toggle('背景',True);

  for I := Low(PartNames) to High(PartNames) do
    Check(PFILTER_ITEM_CHECK(Item(PartNames[I],'check'))^.Value = 1,'Part default disabled');
  Toggle('構造物3',False);
  Check(not Same(A,Draw(0)),'Gate absent at the bottom');
  Toggle('構造物3',True);
  B := Draw(6.9);
  SavePNG('03-gate-near');
  Toggle('構造物3',False);
  Check(Same(B,Draw(6.9)),'Gate stayed drawn after passing it');
  Toggle('構造物3',True);
  Track('視点中心X',1.23);
  B := Draw(5.92);
  SavePNG('04-gate-clipping');
  Toggle('構造物3',False);
  Check(not Same(B,Draw(5.92)),'Near-plane clipping discarded the remaining gate');
  Toggle('構造物3',True);
  Track('視点中心X',0);
  B := Draw(16.0);
  SavePNG('05-climb');
  Track('視点中心X',0.60);
  Check(not Same(B,Draw(16.0)),'Eye translation had no effect');
  Track('視点中心X',0);
  Track('消失点X',16);
  Check(not Same(B,Draw(16.0)),'Horizontal vanishing point had no effect');
  Track('消失点X',0);
  Track('消失点Y',-13);
  Check(not Same(B,Draw(16.0)),'Vertical vanishing point had no effect');
  Track('消失点Y',5);

  B := Draw(90);
  SavePNG('06-shrine');
  Toggle('構造物1',False);
  Check(not Same(B,Draw(90)),'The upper shrine is missing');
  Toggle('構造物1',True);
  Check(Same(B,Draw(100)),'Route did not stop at the terminal');
  Choose('昇降方向',Ord(sdDownView));
  B := Draw(10.5);
  SavePNG('07-descent');
  Toggle('床・地面',False);
  Draw(10.5);
  I := (Scene.Height*2 div 3)*Scene.Width+Scene.Width div 2;
  Check(not CompareMem(@B[I],@Picture[I],SizeOf(TPIXEL_RGBA)),
    'Default descent does not frame a tread near the center');
  Toggle('床・地面',True);
  Check(not Same(B,Draw(15)),'Descent did not move');
  Track('消失点Y',20);
  Check(not Same(B,Draw(10.5)),'Vertical vanishing point did not adjust descent');
  Track('消失点Y',5);
  Draw(0);
  SavePNG('09-descent-start');
  Draw(90);
  SavePNG('10-descent-exit');
  Choose('昇降方向',0);
  for I := Low(PartNames) to High(PartNames) do Toggle(PartNames[I],False);
  Toggle('背景',False);
  B := Draw(0);
  for P in B do Check((P.A = 0) and (P.R = 0) and (P.G = 0) and (P.B = 0),
    'Disabling all parts did not clear RGBA');
  for I := Low(PartNames) to High(PartNames) do Toggle(PartNames[I],True);
  Toggle('背景',True);
  Color := Item('構造物3の色','color');
  PreviousColor := Color^;
  Color^.R := 85;
  Color^.G := 124;
  Color^.B := 156;
  Check(not Same(A,Draw(0)),'Gate color did not change');
  Color^ := PreviousColor;
  Writeln('PASS: seed, controls, gate traversal, vanishing points, terrain and RGBA');
end;

procedure CheckReverseDescent;
const
  Fractions: array[0..4] of Double = (0, 0.18, 0.46, 0.74, 1);
var
  Gait: TGait;
  Fraction, Duration: Double;
  Forward: TPixels;
  Options: PSelectOption;
begin
  Options := PSelectOption(PFILTER_ITEM_SELECT(Item('昇降方向','select'))^.List);
  Check((Options[0].Name = '上り') and (Options[0].Value = Ord(sdUp)) and
    (Options[1].Name = '下り') and (Options[1].Value = Ord(sdDown)) and
    (Options[2].Name = '下り視点') and (Options[2].Value = Ord(sdDownView)) and
    (Options[3].Name = nil),'Incorrect direction options or order');

  Track('視点中心X',0.4);
  Track('消失点X',11);
  Track('消失点Y',-8);
  for Gait := Low(TGait) to High(TGait) do
  begin
    Choose('動作',Ord(Gait));
    Duration := RouteLength(38)/(StepDepth*StepsPerSecond[Gait]);
    for Fraction in Fractions do
    begin
      Choose('昇降方向',Ord(sdUp));
      Forward := Draw(Duration*(1-Fraction));
      Choose('昇降方向',Ord(sdDown));
      Check(Same(Forward,Draw(Duration*Fraction)),'Descent is not the reverse of ascent');
    end;
  end;
  Choose('動作',Ord(sgWalk));
  SetMode(tmSections);
  Forward := Draw(2.0);
  Check(Same(Forward,Draw(4.0)),'Reverse descent moved while stopped');
  Forward := Draw(4.5);
  SetMode(tmUnavailable);
  Check(Same(Forward,Draw(3.0)),'Reverse descent did not resume from the stop');
  Track('視点中心X',0);
  Track('消失点X',0);
  Track('消失点Y',5);
  Choose('昇降方向',Ord(sdUp));
  Writeln('PASS: direction order and reversed ascent with walking, running and stops');
end;

procedure CheckRunningStride;
var
  Settings: TStepSettings;
  A, B: TStepPose;
  BaseY, MaxBob: Double;
  I: Integer;
begin
  Settings := Default(TStepSettings);
  Settings.World.Steps := 38;
  Settings.EyeHeight := 1.57;
  Settings.BobStrength := 1;
  Settings.Gait := sgRun;
  A := StepPose(Settings,StepDepth*4);
  B := StepPose(Settings,StepDepth*5.75);
  Check(SameValue(A.Y,B.Y,1E-9),'Running does not repeat at the longer stride');
  B := StepPose(Settings,StepDepth*5);
  Check(Abs(A.Y-B.Y)>0.005,'Running still repeats every stair tread');
  Settings.BobStrength := 0;
  A := StepPose(Settings,StepDepth*4);
  BaseY := A.Y;
  Settings.BobStrength := 1;
  MaxBob := 0;
  for I := 0 to 60 do
  begin
    A := StepPose(Settings,StepDepth*(4+1.75*I/60));
    MaxBob := Max(MaxBob,Abs(A.Y-BaseY));
  end;
  Check((MaxBob>0.015) and (MaxBob<0.036),'Standard running bob is outside the intended range');
  Writeln('PASS: longer running stride and toned-down vertical motion');
end;

procedure CheckDayCycle;
const
  ClimbTime = 16.0;
  ShrineTime = 90.0;
var
  HourItem: PFILTER_ITEM_TRACK;
  Midday, Dawn, Sunset, Night, Dark, Transparent, ShrineNight: TPixels;
  ClearPixels, ChangedTreads, X, Y, I: Integer;

  function AverageBrightness(const Pixels: TPixels): Double;
  var
    P: TPIXEL_RGBA;
    Total: Int64;
  begin
    Total := 0;
    for P in Pixels do Inc(Total,3*P.R+6*P.G+P.B);
    Result := Total/(10.0*Length(Pixels));
  end;

  function WarmPixels(const Pixels: TPixels): Integer;
  var
    P: TPIXEL_RGBA;
  begin
    Result := 0;
    for P in Pixels do
      if (P.R > 145) and (Integer(P.R)-P.G > 15) and (Integer(P.G)-P.B > 22) then
        Inc(Result);
  end;

begin
  HourItem := Item('時刻','track');
  Check((HourItem^.Value = 12) and (HourItem^.S = 0) and (HourItem^.E = 24),
    'Time-of-day control has the wrong default or range');
  Midday := Draw(ClimbTime);
  Track('時刻',6);
  Dawn := Draw(ClimbTime);
  SavePNG('11-dawn');
  Track('時刻',18.4);
  Sunset := Draw(ClimbTime);
  SavePNG('12-sunset');
  Check(not Same(Midday,Dawn) and not Same(Dawn,Sunset),'Day palettes do not differ');
  Check((AverageBrightness(Dawn)<AverageBrightness(Midday)) and
    (AverageBrightness(Sunset)<AverageBrightness(Midday)),'Twilight is brighter than midday');
  Track('時刻',18.5);
  Check(not Same(Sunset,Draw(ClimbTime)),'The time palette is quantized to whole hours');

  Track('時刻',0);
  Night := Draw(ClimbTime);
  SavePNG('13-midnight');
  Check(AverageBrightness(Night) < AverageBrightness(Midday)*0.36,
    'Midnight is too bright for the outdoors');
  Check(WarmPixels(Night)>10,'No stone lantern appears lit at midnight');
  Track('時刻',24);
  Check(Same(Night,Draw(ClimbTime)),'The day cycle fails to wrap at midnight');

  Toggle('照明',False);
  Dark := Draw(ClimbTime);
  Check(AverageBrightness(Dark)<AverageBrightness(Midday)*0.20,
    'Unlit scenery must stay dark at midnight');
  Check(WarmPixels(Dark) = 0,'The stone lanterns are still emitting with lighting off');
  ChangedTreads := 0;
  for Y := Scene.Height div 2 to Scene.Height-1 do
    for X := Scene.Width*7 div 16 to Scene.Width*9 div 16 do
    begin
      I := Y*Scene.Width+X;
      if Integer(Night[I].R)-Dark[I].R > 4 then Inc(ChangedTreads);
    end;
  Check(ChangedTreads>100,'Stone lanterns do not illuminate nearby stairs');
  Toggle('照明',True);

  Toggle('背景',False);
  Transparent := Draw(ClimbTime);
  ClearPixels := 0;
  for I := 0 to High(Transparent) do
    if Transparent[I].A = 0 then Inc(ClearPixels)
    else Check((Transparent[I].A = 255) and CompareMem(@Night[I],@Transparent[I],SizeOf(TPIXEL_RGBA)),
      'Night background toggle changed lit scenery');
  Check((ClearPixels>0) and (ClearPixels<Length(Transparent)),'No transparent night sky');
  Toggle('背景',True);

  ShrineNight := Draw(ShrineTime);
  SavePNG('14-shrine-midnight');
  Check(WarmPixels(ShrineNight)>100,'No shrine lantern appears lit at midnight');
  Toggle('照明',False);
  Check(WarmPixels(Draw(ShrineTime)) = 0,'The shrine lanterns are still emitting with lighting off');
  Toggle('照明',True);
  Track('時刻',12);
  Check(Same(Midday,Draw(ClimbTime)),'Seeking back to midday did not restore the color');
  Writeln('PASS: daylight cycle, dark midnight, shrine and stair lights, scope and transparent sky');
end;

procedure CheckHouse;
const
  Climb = 4.8;
  Descend = 4.9;
var
  Options: PSelectOption;
  Day, Night, Midnight, Wall, Upper, Lower: TPixels;
  Center: Integer;
  Duration: Double;

  function BrightPixels(const Pixels: TPixels; Threshold: Byte): Integer;
  var
    P: TPIXEL_RGBA;
  begin
    Result := 0;
    for P in Pixels do
      if P.R >= Threshold then Inc(Result);
  end;

  procedure CheckHallSides;
  const
    Sides: array[0..1] of Integer = (-1,1);
  var
    Side: Integer;
    P: TPIXEL_RGBA;
  begin
    for Side in Sides do
    begin
      Track('視点中心X',Side*2.65);
      Track('消失点X',-Side*42);
      for P in Draw(90) do
        Check(P.A = 255,'An end of the house hall exposes the background');
    end;
    Track('視点中心X',0);
    Track('消失点X',0);
  end;

begin
  Options := PSelectOption(PFILTER_ITEM_SELECT(Item('種類','select'))^.List);
  Check((Options[0].Name = '神社') and (Options[0].Value = Ord(stShrine)) and
    (Options[1].Name = '家') and (Options[1].Value = Ord(stHouse)) and
    (Options[2].Name = '学校') and (Options[2].Value = Ord(stSchool)) and
    (Options[3].Name = '住宅街') and (Options[3].Value = Ord(stNeighborhood)) and
    (Options[4].Name = 'らせん') and (Options[4].Value = Ord(stSpiral)) and
    (Options[5].Name = '非常出口') and (Options[5].Value = Ord(stEmergency)) and
    (Options[6].Name = nil),'Incorrect scene options or order');
  Choose('種類',Ord(stHouse));
  Draw(0);
  SavePNG('15-house-approach');
  Day := Draw(Climb);
  SavePNG('16-house-stairs');
  Check(BrightPixels(Day,120)>1000,'The house is dark in daylight');
  Upper := Draw(90);
  SavePNG('17-house-upper-hall');
  Check(Same(Upper,Draw(100)),'House ascent did not stop before the far wall');

  Duration := RouteLength(15,stHouse)/(StepDepth*StepsPerSecond[sgWalk]);
  Choose('昇降方向',Ord(sdDown));
  Check(Same(Upper,Draw(0)) and Same(Day,Draw(Duration-Climb)),
    'House reverse descent does not reproduce ascent');
  Choose('昇降方向',Ord(sdDownView));
  Draw(Descend);
  SavePNG('18-house-descent');
  Lower := Draw(90);
  SavePNG('19-house-lower-hall');
  Check(not Same(Upper,Lower) and Same(Lower,Draw(100)),'Missing lower hall or endpoint');

  // 上下とも、背景を外した状態で中央が壁に遮られる。
  Center := (Scene.Height div 2)*Scene.Width+Scene.Width div 2;
  Toggle('背景',False);
  Wall := Draw(90);
  Check(Wall[Center].A = 255,'No dead-end wall at the lower hall');
  CheckHallSides;
  Toggle('側壁',False);
  Wall := Draw(90);
  Check(Wall[Center].A = 0,'The lower wall did not respond to its visibility control');
  Toggle('側壁',True);
  Choose('昇降方向',Ord(sdUp));
  Wall := Draw(90);
  Check(Wall[Center].A = 255,'No dead-end wall at the upper hall');
  CheckHallSides;
  Toggle('側壁',False);
  Wall := Draw(90);
  Check(Wall[Center].A = 0,'The upper wall did not respond to its visibility control');
  Toggle('側壁',True);
  Toggle('背景',True);

  Track('家の段数',18);
  Check(not Same(Day,Draw(Climb)),'House stair count has no effect');
  Track('家の段数',15);
  Track('家の階段の幅',2);
  Check(not Same(Day,Draw(Climb)),'House stair width has no effect');
  Track('家の階段の幅',1.42);

  Track('時刻',21);
  Night := Draw(Climb);
  SavePNG('20-house-night');
  Check(BrightPixels(Night,120)<BrightPixels(Day,120),'The house is as bright at night as in daylight');
  Check(BrightPixels(Night,145)>20,'The house lights are missing at night');
  Draw(90);
  SavePNG('21-house-hall-night');
  Toggle('照明',False);
  Check(BrightPixels(Draw(90),145) = 0,'The house lights cannot be switched off');
  Toggle('照明',True);

  Track('時刻',0);
  Midnight := Draw(Climb);
  SavePNG('22-house-midnight');
  Check(BrightPixels(Midnight,45) = 0,'House lights are still on at midnight');
  Draw(90);
  SavePNG('23-house-hall-midnight');
  Track('時刻',24);
  Check(Same(Midnight,Draw(Climb)),'The house does not wrap at midnight');
  Track('時刻',12);
  Check(Same(Day,Draw(Climb)),'House daylight changed after going back in time');
  Choose('種類',Ord(stShrine));
  Writeln('PASS: house layout, direction modes, sizes and night lighting with midnight blackout');
end;

procedure CheckSchool;
var
  Settings: TStepSettings;
  Entry, Middle, ExitPose: TStepPose;
  LandingStart, Turn, Speed, Duration, MidTurn, FloorTurn: Double;
  Up, Landing, Finish: TPixels;
  P: TPIXEL_RGBA;
begin
  Settings := Default(TStepSettings);
  Settings.World.SceneType := stSchool;
  Settings.World.Steps := 48;
  Settings.World.Width := SchoolDefaultWidth;
  Turn := Pi*SchoolLaneOffset(Settings.World.Width);
  LandingStart := SchoolApproach+SchoolRun;
  Entry := StepPose(Settings,LandingStart);
  Middle := StepPose(Settings,LandingStart+Turn/2);
  ExitPose := StepPose(Settings,LandingStart+Turn);
  Check(SameValue(Entry.Y,SchoolFloorRise,1E-9) and
    SameValue(Entry.Y,Middle.Y,1E-9) and SameValue(ExitPose.Y,Entry.Y,1E-9),
    'The 12-step landing is not flat');
  Check((Entry.X < 0) and (ExitPose.X > 0) and
    (Entry.ForwardZ > 0.99) and (Middle.ForwardX > 0.99) and (ExitPose.ForwardZ < -0.99),
    'The landing does not turn the camera into the next flight');
  ExitPose := StepPose(Settings,SchoolApproach+2*SchoolRun+Turn);
  Check((ExitPose.Y > 4.4) and SameValue(ExitPose.Y,2*SchoolFloorRise,1E-9),
    'The floor landing has the wrong story height');

  Choose('種類',Ord(stSchool));
  Speed := SchoolStepDepth*StepsPerSecond[sgWalk];
  Duration := RouteLength(48,stSchool,Settings.World.Width)/Speed;
  MidTurn := (LandingStart+0.67*Turn)/Speed;

  Up := Draw(4.7);
  SavePNG('24-school-up');
  Landing := Draw((LandingStart+0.08*Turn)/Speed);
  SavePNG('25-school-landing');
  Draw(MidTurn);
  SavePNG('26-school-turn');
  Check(not Same(Landing,Picture) and not Same(Up,Landing),'The school flight and landing look the same');
  Draw((LandingStart+Turn+0.92)/Speed);
  SavePNG('27-school-next-flight');

  Choose('昇降方向',Ord(sdDown));
  Check(Same(Up,Draw(Duration-4.7)),'School reverse descent does not reproduce ascent');
  Choose('昇降方向',Ord(sdDownView));
  Draw(Duration-(LandingStart+Turn+2.32)/Speed);
  SavePNG('28-school-down-view');

  Choose('昇降方向',Ord(sdUp));
  FloorTurn := (SchoolApproach+2*SchoolRun+1.37*Turn)/Speed;
  Draw(FloorTurn);
  SavePNG('29-school-floor-corridor');
  Toggle('背景',False);
  Finish := Draw(FloorTurn);
  SavePNG('31-school-floor-transparent');
  for P in Finish do Check(P.A = 255,'The school corridor exposes the background');
  Toggle('背景',True);
  Finish := Draw(Duration+1);
  SavePNG('30-school-floor-finish');
  Track('学校の段数',53);
  Check(Same(Finish,Draw(Duration+1)),'Partial school floors were not rounded down');
  Track('学校の段数',47);
  Check(not Same(Finish,Draw(Duration+1)),'School stair count did not change the route');

  Track('学校の段数',12);
  Finish := Draw(90);
  Check(Same(Finish,Draw(100)),'The one-flight school route does not stop at its landing');
  Track('学校の段数',240);
  Draw(110);
  Track('学校の段数',48);
  Choose('種類',Ord(stShrine));
  Writeln('PASS: school switchbacks, level landings, direction modes and truncated step counts');
end;

procedure CheckNeighborhood;
const
  StepTime = 13.0;
var
  Options: PSelectOption;
  Settings: TStepSettings;
  Pose: TStepPose;
  Direction: TStepDirection;
  Left, Right, Night, Day, Finish: TPixels;
  Speed, Duration: Double;
begin
  Options := PSelectOption(PFILTER_ITEM_SELECT(Item('通る側','select'))^.List);
  Check((Options[0].Name = '左側') and (Options[0].Value = Ord(wsLeft)) and
    (Options[1].Name = '右側') and (Options[1].Value = Ord(wsRight)) and
    (Options[2].Name = nil),'The neighborhood walk-side options are incorrect');

  Settings := Default(TStepSettings);
  Settings.World.SceneType := stNeighborhood;
  Settings.World.Steps := 40;
  Settings.World.Width := 3.2;
  for Direction := Low(TStepDirection) to High(TStepDirection) do
  begin
    Settings.Direction := Direction;
    Settings.WalkSide := wsLeft;
    Settings.EyeX := 0;
    Pose := StepPose(Settings,9);
    Check(SameValue(Pose.X,-0.8,1E-6),'The left route changed side with the camera direction');
    Settings.WalkSide := wsRight;
    Pose := StepPose(Settings,9);
    Check(SameValue(Pose.X,0.8,1E-6),'The right route changed side with the camera direction');
    Settings.EyeX := 8;
    Pose := StepPose(Settings,9);
    Check((Pose.X >= 0.22) and (Pose.X < 1.61),'An eye offset crossed the central railing');
  end;

  Choose('種類',Ord(stNeighborhood));
  Choose('通る側',Ord(wsLeft));
  Draw(0);
  SavePNG('32-neighborhood-approach');
  Left := Draw(StepTime);
  SavePNG('33-neighborhood-left');
  Toggle('側壁',False);
  Check(Same(Left,Draw(StepTime)),'The neighborhood has stair walls on the outer edges');
  Toggle('側壁',True);
  Choose('通る側',Ord(wsRight));
  Right := Draw(StepTime);
  SavePNG('34-neighborhood-right');
  Check(not Same(Left,Right),'Both neighborhood routes render the same view');
  Toggle('手すり',False);
  Check(not Same(Right,Draw(StepTime)),'No central rail in the neighborhood');
  Toggle('手すり',True);
  Choose('昇降方向',Ord(sdDown));
  Speed := StepDepth*StepsPerSecond[sgWalk];
  Duration := RouteLength(40,stNeighborhood)/Speed;
  Check(Same(Right,Draw(Duration-StepTime)),'Neighborhood descent does not reverse ascent');
  Choose('昇降方向',Ord(sdDownView));
  Draw(10);
  SavePNG('35-neighborhood-down-view');
  Choose('昇降方向',Ord(sdUp));
  Day := Draw(StepTime);
  Track('時刻',22);
  Night := Draw(StepTime);
  SavePNG('36-neighborhood-night');
  Check(not Same(Day,Night),'Neighborhood outdoor lighting ignored the time');
  Toggle('照明',False);
  Check(not Same(Night,Draw(StepTime)),'The neighborhood street lighting had no effect');
  Toggle('照明',True);
  Track('時刻',12);

  Finish := Draw(90);
  SavePNG('37-neighborhood-upper-road');
  Track('住宅街の段数',44);
  Check(not Same(Finish,Draw(90)),'Neighborhood step count did not change the path');
  Track('住宅街の段数',40);
  Choose('昇降方向',Ord(sdDownView));
  Draw(90);
  SavePNG('38-neighborhood-lower-road');
  Choose('昇降方向',Ord(sdUp));
  Choose('通る側',Ord(wsLeft));
  Choose('種類',Ord(stShrine));
  Writeln('PASS: neighborhood concrete stairway, center rail, both sides, reverse and outdoor lights');
end;

procedure CheckSpiral;
var
  Settings: TStepSettings;
  Pose, ReversePose: TStepPose;
  Arc, Approach, Along, AxisZ, Length, Speed, Time: Double;
  I: Integer;
  Mid, ExitView, Night: TPixels;
begin
  Settings := Default(TStepSettings);
  Settings.EyeHeight := 1.57;
  Settings.World.SceneType := stSpiral;
  Settings.World.Steps := SpiralDefaultSteps;
  Settings.World.Width := SpiralDefaultWidth;
  Arc := SpiralTreadDepth(SpiralDefaultSteps,Settings.World.Width)*SpiralDefaultSteps;
  Approach := LowerApproach[stSpiral];
  AxisZ := SpiralAxisZ(Settings.World.Width);
  Length := RouteLength(SpiralDefaultSteps,stSpiral,Settings.World.Width);
  Pose := StepPose(Settings,0);
  Check((SpiralWallZ-Pose.Z<6.25) and (Pose.Z<AxisZ),'The starting view is too far from the building');
  for I := 0 to 4 do
  begin
    Along := Approach+Arc*I/4;
    Settings.Direction := sdUp;
    Pose := StepPose(Settings,Along);
    Check(SameValue(Pose.X,Arc/(2*Pi)*Cos(Pi*I/2),1E-6) and
      SameValue(Pose.Z,AxisZ+Arc/(2*Pi)*Sin(Pi*I/2),1E-6),'The spiral route is not one complete turn');
    Check(SameValue(Hypot(Pose.ForwardX,Pose.ForwardZ),1.0,1E-8),'The spiral aim is not normalized');
    Settings.Direction := sdDown;
    ReversePose := StepPose(Settings,Length-Along);
    Check(SameValue(Pose.X,ReversePose.X,1E-8) and SameValue(Pose.Y,ReversePose.Y,1E-8) and
      SameValue(Pose.Z,ReversePose.Z,1E-8) and SameValue(Pose.ForwardX,ReversePose.ForwardX,1E-8) and
      SameValue(Pose.ForwardZ,ReversePose.ForwardZ,1E-8),'Descent did not reverse the spiral route');
  end;
  Check(SameValue(Pose.Y,Settings.EyeHeight+SpiralFloorHeight,1E-8),
    'Spiral top does not meet the upper landing');
  Settings.Direction := sdDownView;
  Pose := StepPose(Settings,Length-Approach-Arc/2);
  Check((Pose.ForwardZ>0.9) and (Pose.VanishingY<-45),'Down-view camera is not facing down the spiral');

  Choose('種類',Ord(stSpiral));
  Speed := StepsPerSecond[sgWalk]*SpiralTreadDepth(SpiralDefaultSteps,Settings.World.Width);
  Draw(0);
  SavePNG('39-spiral-approach');
  Time := (Approach+Arc*0.21)/Speed;
  Mid := Draw(Time);
  SavePNG('40-spiral-climb');
  Toggle('手すり',False);
  Check(not Same(Mid,Draw(Time)),'The spiral rail toggle had no effect');
  Toggle('手すり',True);
  Choose('昇降方向',Ord(sdDown));
  Check(Same(Mid,Draw(Length/Speed-Time)),'Spiral reverse playback differs');
  Choose('昇降方向',Ord(sdDownView));
  Check(not Same(Mid,Draw((Length-Approach-Arc*0.69)/Speed)),'Spiral down view did not change');
  SavePNG('41-spiral-down-view');
  Choose('昇降方向',Ord(sdUp));

  ExitView := Draw(80);
  SavePNG('42-spiral-exit');
  Toggle('構造物1',False);
  Check(not Same(ExitView,Draw(80)),'Spiral exit toggle had no effect');
  Toggle('構造物1',True);
  Track('時刻',22);
  Night := Draw(80);
  SavePNG('43-spiral-night');
  Check(not Same(ExitView,Night),'Spiral day/night did not change');
  Toggle('照明',False);
  Check(not Same(Night,Draw(80)),'Spiral landing light had no effect');
  Toggle('照明',True);
  Track('時刻',12);

  Track('らせん階段の段数',22);
  Track('らせん階段の幅',1.65);
  Check(not Same(Mid,Draw(Time)),'Spiral step count and width had no effect');
  Track('らせん階段の段数',16);
  Track('らせん階段の幅',1.0);
  Check(not Same(Mid,Draw(Time)),'The narrow spiral did not render');
  Track('らせん階段の段数',SpiralDefaultSteps);
  Track('らせん階段の幅',SpiralDefaultWidth);
  Check(Same(Mid,Draw(Time)),'Seeking back to the spiral approach changed the scene');
  Choose('種類',Ord(stShrine));
  Writeln('PASS: spiral route, landing, reverse and forward descent, rails, lights and sizes');
end;

procedure CheckTallSpiral;
const
  Counts: array[0..5] of Integer = (18,26,36,53,72,180);
  Floors: array[0..5] of Integer = (2,2,3,4,5,11);
var
  Settings: TStepSettings;
  Pose, DownPose: TStepPose;
  I, Turns: Integer;
  Length, Arc, Angle, Time, Speed: Double;
  HighView, NightExit: TPixels;
begin
  Settings := Default(TStepSettings);
  Settings.World.SceneType := stSpiral;
  Settings.World.Width := SpiralDefaultWidth;
  Settings.EyeHeight := 1.57;
  for I := Low(Counts) to High(Counts) do
  begin
    Settings.World.Steps := Counts[I];
    Turns := Floors[I]-1;
    Check(SpiralTurns(Counts[I]) = Turns,'The spiral step count selected the wrong floor');
    Length := RouteLength(Counts[I],stSpiral,Settings.World.Width);
    Arc := SpiralTreadDepth(Counts[I],Settings.World.Width)*Counts[I];
    Angle := Arc/(SpiralInnerRadius+Settings.World.Width/2);
    Check(SameValue(Angle,Turns*2*Pi,1E-8),'The spiral landing no longer faces the door');
    Settings.Direction := sdUp;
    Pose := StepPose(Settings,Length);
    Settings.Direction := sdDownView;
    DownPose := StepPose(Settings,0);
    Check(SameValue(Pose.Y,Settings.EyeHeight+Turns*SpiralFloorHeight,1E-8) and
      SameValue(Pose.Y,DownPose.Y,1E-8) and SameValue(Pose.Z,DownPose.Z,1E-8),
      'The spiral camera did not reach both ends at the expected heights');
  end;

  Choose('種類',Ord(stSpiral));
  Track('らせん階段の段数',54);
  Length := RouteLength(54,stSpiral,Settings.World.Width);
  Arc := SpiralTreadDepth(54,Settings.World.Width)*54;
  Speed := StepsPerSecond[sgWalk]*SpiralTreadDepth(54,Settings.World.Width);
  Time := (LowerApproach[stSpiral]+Arc*0.71)/Speed;
  HighView := Draw(Time);
  SavePNG('44-spiral-fourth-floor-climb');
  Choose('昇降方向',Ord(sdDown));
  Check(Same(HighView,Draw(Length/Speed-Time)),'Reverse playback changed on the tall spiral');
  Choose('昇降方向',Ord(sdDownView));
  Track('消失点Y',-20);
  Draw(1.7);
  SavePNG('45-spiral-fourth-floor-down');
  Track('消失点Y',5);
  Choose('昇降方向',Ord(sdUp));
  Track('時刻',22);
  NightExit := Draw(90);
  SavePNG('46-spiral-fourth-floor-night');
  Toggle('照明',False);
  Check(not Same(NightExit,Draw(90)),'The fourth-floor exit light did not move to the upper landing');
  Toggle('照明',True);
  Track('時刻',12);

  Track('らせん階段の段数',SpiralMaxSteps);
  Choose('昇降方向',Ord(sdDownView));
  HighView := Draw(1.7);
  SavePNG('47-spiral-eleventh-floor-down');
  Toggle('床・地面',False);
  Check(not Same(HighView,Draw(1.7)),'The upper-floor street visibility did not change');
  Toggle('床・地面',True);
  Toggle('遠景',False);
  Check(not Same(HighView,Draw(1.7)),'The upper-floor building visibility did not change');
  Toggle('遠景',True);
  Track('らせん階段の段数',SpiralDefaultSteps);
  Choose('昇降方向',Ord(sdUp));
  Choose('種類',Ord(stShrine));
  Writeln('PASS: spiral upper floors, recorded stair counts, reverse playback and height-dependent lighting');
end;

procedure CheckEmergency;
var
  Settings: TStepSettings;
  FirstLanding, Middle, NextFlight, Top: TStepPose;
  Length, Speed, LandingStart, Turn, Time: Double;
  Landing, Grounded, HighView: TPixels;
begin
  Settings := Default(TStepSettings);
  Settings.World.SceneType := stEmergency;
  Settings.World.Steps := EmergencyDefaultSteps;
  Settings.World.Width := SpiralDefaultWidth;
  Settings.EyeHeight := 1.57;
  Turn := Pi*EmergencyLaneOffset(Settings.World.Width);
  LandingStart := LowerApproach[stEmergency]+EmergencyRun;
  Length := RouteLength(EmergencyDefaultSteps,stEmergency,Settings.World.Width);
  FirstLanding := StepPose(Settings,LandingStart);
  Middle := StepPose(Settings,LandingStart+Turn/2);
  NextFlight := StepPose(Settings,LandingStart+Turn);
  Check(SameValue(FirstLanding.Y,Settings.EyeHeight+SpiralFloorHeight/2,1E-8) and
    SameValue(Middle.Y,FirstLanding.Y,1E-8) and SameValue(NextFlight.Y,FirstLanding.Y,1E-8),
    'The outdoor switchback does not have a level landing');
  Check((FirstLanding.ForwardX<-0.99) and (NextFlight.ForwardX>0.99) and
    (FirstLanding.Z<Middle.Z) and (Middle.Z<NextFlight.Z),
    'The outdoor landing did not change the direction or lane');
  Top := StepPose(Settings,Length);
  Check((Top.ForwardZ>0.99) and SameValue(Top.Y,Settings.EyeHeight+2*SpiralFloorHeight,1E-8),
    'The emergency stair does not end at the door of the third floor');

  Choose('種類',Ord(stEmergency));
  Speed := StepsPerSecond[sgWalk]*EmergencyStepDepth;
  Grounded := Draw(0);
  SavePNG('48-emergency-approach');
  Time := (LandingStart+Turn*0.37)/Speed;
  Landing := Draw(Time);
  SavePNG('49-emergency-switchback');
  Toggle('手すり',False);
  Check(not Same(Landing,Draw(Time)),'The outdoor stair rail toggle failed');
  Toggle('手すり',True);
  Choose('昇降方向',Ord(sdDown));
  Check(Same(Landing,Draw(Length/Speed-Time)),'Reverse playback altered the outdoor switchback');
  Choose('昇降方向',Ord(sdDownView));
  HighView := Draw(2.2);
  Check(not Same(Grounded,HighView),'The down view remained at ground level');
  SavePNG('50-emergency-down');
  Choose('昇降方向',Ord(sdUp));
  Draw(90);
  SavePNG('51-emergency-exit');

  Track('非常出口の段数',18);
  HighView := Draw(90);
  Track('非常出口の段数',35);
  Check(Same(Draw(90),HighView),'Emergency stair flights were not rounded down by level');
  Track('非常出口の段数',EmergencyMaxSteps);
  Choose('昇降方向',Ord(sdDownView));
  Draw(2.2);
  SavePNG('52-emergency-eleventh-floor');
  Track('非常出口の段数',EmergencyDefaultSteps);
  Choose('昇降方向',Ord(sdUp));
  Choose('種類',Ord(stShrine));
  Writeln('PASS: outdoor steel stairs, switchback landings, top door, reverse playback and upper floors');
end;

procedure Benchmark;
var
  Timer: TStopwatch;
  I: Integer;
begin
  Scene.Width := 1920;
  Scene.Height := 1080;
  Draw(0);
  Timer := TStopwatch.StartNew;
  for I := 0 to 29 do Draw(I*0.61);
  Timer.Stop;
  Writeln(Format('1080p, 38 steps, %0.1f ms/frame (30 frames, includes capture)',
    [Timer.Elapsed.TotalMilliseconds/30]));
  Track('段数',3000);
  Timer := TStopwatch.StartNew;
  Draw(230);
  Timer.Stop;
  Writeln(Format('1080p, 3000 steps, first render %0.1f ms',[Timer.Elapsed.TotalMilliseconds]));
  Timer := TStopwatch.StartNew;
  for I := 0 to 29 do Draw(230+I*0.66);
  Timer.Stop;
  Writeln(Format('1080p, 3000 steps, %0.1f ms/frame (30 frames, includes capture)',
    [Timer.Elapsed.TotalMilliseconds/30]));
  SavePNG('08-long-staircase');
end;

procedure Sequence;
var
  I: Integer;
begin
  Scene.Width := 960;
  Scene.Height := 540;
  Track('速度',185);
  for I := 0 to 479 do
  begin
    Draw(I/24);
    SavePNG(Format('frame-%.4d',[I]));
  end;
end;

var
  Plugin: HMODULE;
  Init: TInitialize;
  Required: TRequired;
  GetTable: TGetTable;
  Uninitialize: TUninitialize;
begin
  try
    Plugin := LoadLibrary(PChar(ParamStr(1)));
    if Plugin = 0 then RaiseLastOSError;
    try
      Init := GetProcAddress(Plugin,'InitializePlugin');
      Required := GetProcAddress(Plugin,'RequiredVersion');
      GetTable := GetProcAddress(Plugin,'GetFilterPluginTable');
      Uninitialize := GetProcAddress(Plugin,'UninitializePlugin');
      Check(Assigned(Init) and Assigned(Required) and Assigned(GetTable) and
        Assigned(Uninitialize),'Missing export');
      Check((Required() = 2011600) and (Init(2011500) = 0) and
        (Init(2011600) = 1),'Incorrect supported version');
      Table := GetTable();
      Check((Table <> nil) and (Table^.Name = '階段演出') and (Table^.Label_ = 'SYNC') and
        (Table^.Flag = 21) and not Assigned(Table^.Func_Proc_Audio),'Incorrect registration');
      Check(PFILTER_ITEM_SELECT(Item('種類','select'))^.List^.Name = '神社','Incorrect type');
      Video.UserData := Table^.Func_Create(13);
      Check(Video.UserData <> nil,'Session creation failed');
      try
        Scene.Width := 960;
        Scene.Height := 540;
        Scene.Rate := FramesPerSecond;
        Scene.Scale := 1;
        Obj.FrameS := First;
        Obj.FrameE := First+30000;
        Obj.Handle := Pointer(1);
        Obj.EffectHandle := Pointer(2);
        Edit.GetObjectSectionNum := SectionCount;
        Edit.GetObjectSectionFrame := SectionFrame;
        Edit.GetEffectTrackInfo := GetTrackInfo;
        Edit.GetEffectTrackValue := GetSpeed;
        Video.Object_ := @Obj;
        Video.Scene := @Scene;
        Video.SetImageData := Capture;
        if ParamCount >= 2 then
        begin
          ImageDirectory := IncludeTrailingPathDelimiter(ParamStr(2));
          ForceDirectories(ImageDirectory);
        end;
        if ParamStr(3) = '--sequence' then Sequence
        else
        begin
          CheckLookAround;
          CheckMotion;
          CheckScene;
          CheckReverseDescent;
          CheckRunningStride;
          CheckDayCycle;
          CheckHouse;
          CheckSchool;
          CheckNeighborhood;
          CheckSpiral;
          CheckTallSpiral;
          CheckEmergency;
          Benchmark;
        end;
      finally
        Table^.Func_Destroy(13,Video.UserData);
      end;
      Uninitialize();
    finally
      FreeLibrary(Plugin);
    end;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName+': '+E.Message);
      Halt(1);
    end;
  end;
end.

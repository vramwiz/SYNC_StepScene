unit StepScene_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// GUI 項目の登録と評価。速度トラックを先頭から積分し、現在の進行距離を返す。

interface

uses AviUtl2FilterTypes, StepScene_Settings;

// DLL の静的な項目を登録する。ホストへ渡すポインターは DLL が所有する。
procedure RegisterStepSceneParameters;
// Video はコールバックの間だけ借用する。設定を値として取り出し、速度履歴から位置を求める。
procedure ReadStepSceneFrame(Video: PFILTER_PROC_VIDEO; out Settings: TStepSettings;
  out Pose: TStepPose);

implementation

uses System.Math, PluginFilterTable, Motion_Gaze;

type
  TIntegrationMode = (imSampled, imConstant, imSections, imLinear);

const
  SpeedName = '速度';
  DefaultSteps = 38;
  DefaultWidth = 2.6;
  HouseDefaultSteps = 15;
  HouseDefaultWidth = 1.42;
  SchoolDefaultSteps = 48;
  SchoolMaxSteps = 240;
  NeighborhoodDefaultSteps = 40;
  NeighborhoodDefaultWidth = 3.20;
  NeighborhoodMaxSteps = 360;
  HideWhenDifferent = 1;
  DefaultEyeHeight = 1.57;
  DefaultVanishingY = 5;
  DefaultGrass = 286;
  DefaultTrees = 92;
  DefaultLanterns = 10;
  PartNames: array[TScenePart] of PWideChar = (
    '床・地面','土台','手すり','側壁','天井','照明','周辺景観','遠景',
    '構造物1','構造物2','構造物3');
  ColorNames: array[TScenePart] of PWideChar = (
    '床・地面の色','土台の色','手すりの色','側壁の色','天井の色','照明の色',
    '周辺景観の色','遠景の色','構造物1の色','構造物2の色','構造物3の色');
  Kinds: array[0..6] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'神社'; Value:Ord(stShrine)), (Name:'家の階段'; Value:Ord(stHouse)),
    (Name:'学校の階段'; Value:Ord(stSchool)), (Name:'住宅街'; Value:Ord(stNeighborhood)),
    (Name:'らせん階段'; Value:Ord(stSpiral)), (Name:'非常出口'; Value:Ord(stEmergency)),
    (Name:nil; Value:0));
  WalkSides: array[0..2] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'左側'; Value:Ord(wsLeft)), (Name:'右側'; Value:Ord(wsRight)),
    (Name:nil; Value:0));
  Directions: array[0..3] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'上り'; Value:Ord(sdUp)), (Name:'下り'; Value:Ord(sdDown)),
    (Name:'下り視点'; Value:Ord(sdDownView)), (Name:nil; Value:0));
  Gaits: array[0..2] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'歩く'; Value:Ord(sgWalk)), (Name:'走る'; Value:Ord(sgRun)), (Name:nil; Value:0));

var
  KindItem, DirectionItem, GaitItem, WalkSideItem: TFILTER_ITEM_SELECT;
  StepsTrack, WidthTrack, EyeHeightTrack, EyeXTrack, VanishingXTrack, VanishingYTrack,
  SpeedTrack, OffsetTrack, BobTrack, SeedTrack, GrassTrack, TreeTrack, LanternTrack: TFILTER_ITEM_TRACK;
  HourTrack, HouseStepsTrack, HouseWidthTrack, SchoolStepsTrack, SchoolWidthTrack: TFILTER_ITEM_TRACK;
  NeighborhoodStepsTrack, NeighborhoodWidthTrack, SpiralStepsTrack, SpiralWidthTrack: TFILTER_ITEM_TRACK;
  EmergencyStepsTrack, EmergencyWidthTrack, GazeXTrack, GazeYTrack, GazePeriodTrack: TFILTER_ITEM_TRACK;
  HideSteps, HideWidth, HideHouseSteps, HideHouseWidth, HideSchoolSteps, HideSchoolWidth,
  HideNeighborhoodSteps, HideNeighborhoodWidth, HideWalkSide, HideSpiralSteps,
  HideSpiralWidth, HideEmergencySteps, HideEmergencyWidth: TFILTER_ITEM_HIDE_RULE;
  SkyCheck: TFILTER_ITEM_CHECK;
  PartChecks: array[TScenePart] of TFILTER_ITEM_CHECK;
  PartColors: array[TScenePart] of TFILTER_ITEM_COLOR;
  SkyColor: TFILTER_ITEM_COLOR;
  PartGroup, AmountGroup: TFILTER_ITEM_GROUP;

procedure AddRGB(var Item: TFILTER_ITEM_COLOR; Name: PWideChar; RGB: Cardinal);
begin
  AddColor(Item,Name,Byte(RGB and $FF),Byte((RGB shr 8) and $FF),Byte(RGB shr 16));
end;

function ReadRGB(const Item: TFILTER_ITEM_COLOR): Cardinal;
begin
  Result := (Cardinal(Item.R) shl 16) or (Cardinal(Item.G) shl 8) or Item.B;
end;

procedure RegisterStepSceneParameters;
var
  Part: TScenePart;
begin
  AddSelect(KindItem,'種類',Ord(stShrine),@Kinds[0]);
  AddTrack(StepsTrack,'段数',DefaultSteps,6,3000,1);
  AddTrack(WidthTrack,'階段の幅',DefaultWidth,1.2,8,0.01);
  AddTrack(HouseStepsTrack,'家の段数',HouseDefaultSteps,6,48,1);
  AddTrack(HouseWidthTrack,'家の階段の幅',HouseDefaultWidth,1.0,3.5,0.01);
  AddTrack(SchoolStepsTrack,'学校の段数',SchoolDefaultSteps,SchoolStepsPerFlight,SchoolMaxSteps,1);
  AddTrack(SchoolWidthTrack,'学校の階段の幅',SchoolDefaultWidth,1.2,3.5,0.01);
  AddTrack(NeighborhoodStepsTrack,'住宅街の段数',NeighborhoodDefaultSteps,6,NeighborhoodMaxSteps,1);
  AddTrack(NeighborhoodWidthTrack,'住宅街の階段の幅',NeighborhoodDefaultWidth,1.8,6.8,0.01);
  AddTrack(SpiralStepsTrack,'らせん階段の段数',SpiralDefaultSteps,SpiralMinSteps,SpiralMaxSteps,1);
  AddTrack(SpiralWidthTrack,'らせん階段の幅',SpiralDefaultWidth,1.0,1.65,0.01);
  AddTrack(EmergencyStepsTrack,'非常出口の段数',EmergencyDefaultSteps,EmergencyStepsPerFloor,EmergencyMaxSteps,1);
  AddTrack(EmergencyWidthTrack,'非常出口の階段の幅',SpiralDefaultWidth,1.0,1.65,0.01);
  AddSelect(WalkSideItem,'通る側',Ord(wsLeft),@WalkSides[0]);
  AddHideRule(HideSteps,StepsTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stShrine));
  AddHideRule(HideWidth,WidthTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stShrine));
  AddHideRule(HideHouseSteps,HouseStepsTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stHouse));
  AddHideRule(HideHouseWidth,HouseWidthTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stHouse));
  AddHideRule(HideSchoolSteps,SchoolStepsTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stSchool));
  AddHideRule(HideSchoolWidth,SchoolWidthTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stSchool));
  AddHideRule(HideNeighborhoodSteps,NeighborhoodStepsTrack.Name,KindItem.Name,
    HideWhenDifferent,Ord(stNeighborhood));
  AddHideRule(HideNeighborhoodWidth,NeighborhoodWidthTrack.Name,KindItem.Name,
    HideWhenDifferent,Ord(stNeighborhood));
  AddHideRule(HideWalkSide,WalkSideItem.Name,KindItem.Name,HideWhenDifferent,Ord(stNeighborhood));
  AddHideRule(HideSpiralSteps,SpiralStepsTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stSpiral));
  AddHideRule(HideSpiralWidth,SpiralWidthTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stSpiral));
  AddHideRule(HideEmergencySteps,EmergencyStepsTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stEmergency));
  AddHideRule(HideEmergencyWidth,EmergencyWidthTrack.Name,KindItem.Name,HideWhenDifferent,Ord(stEmergency));
  AddTrack(EyeHeightTrack,'視点の高さ',DefaultEyeHeight,0.35,4,0.01);
  AddTrack(EyeXTrack,'視点中心X',0,-8,8,0.01);
  AddTrack(VanishingXTrack,'消失点X',0,-45,45,0.1);
  AddTrack(VanishingYTrack,'消失点Y',DefaultVanishingY,-45,45,0.1);
  AddTrack(GazeXTrack,'見渡し角度X',DefaultGazeX,0,MaxGazeAngleX,0.1);
  AddTrack(GazeYTrack,'見渡し角度Y',DefaultGazeY,0,MaxGazeAngleY,0.1);
  AddTrack(GazePeriodTrack,'見渡し周期',DefaultGazePeriod,MinGazePeriod,MaxGazePeriod,0.1);
  AddSelect(DirectionItem,'昇降方向',Ord(sdUp),@Directions[0]);
  AddSelect(GaitItem,'動作',Ord(sgWalk),@Gaits[0]);
  AddTrack(SpeedTrack,SpeedName,SpeedDefault,0,SpeedMax,1);
  AddTrack(OffsetTrack,'開始オフセット(秒)',0,0,3600,0.01);
  AddTrack(BobTrack,'上下動の強さ',100,0,250,1);
  AddTrack(HourTrack,'時刻',DefaultHour,0,24,0.1);
  AddCheck(SkyCheck,'背景',1);
  AddRGB(SkyColor,'背景色',DefaultSky);

  AddGroup(PartGroup,'描画パーツ',0);
  for Part := Low(TScenePart) to High(TScenePart) do
  begin
    AddCheck(PartChecks[Part],PartNames[Part],1);
    AddRGB(PartColors[Part],ColorNames[Part],DefaultColors[Part]);
  end;
  AddGroup(AmountGroup,'自動生成',0);
  AddTrack(SeedTrack,'シード値',2026,0,999999,1);
  AddTrack(GrassTrack,'草の生成数',DefaultGrass,0,2000,1);
  AddTrack(TreeTrack,'樹木の生成数',DefaultTrees,0,480,1);
  AddTrack(LanternTrack,'石灯籠の生成数',DefaultLanterns,0,80,1);
end;

function SpeedValue(Value: Double): Double;
begin
  Result := Limit(Value,0,SpeedMax,SpeedDefault)/SpeedDefault;
end;

function IntegratedSpeed(Video: PFILTER_PROC_VIDEO; Time, FPS, Current, Capacity: Double): Double;
var
  Edit: PEDIT_SECTION;
  Obj: POBJECT_INFO;
  Info: TTrackInfo;
  Mode: TIntegrationMode;
  ModeName: string;
  Sections, Section: Integer;
  LastFrame, Target, A, B, F, E, M, Delta, Sum, Left, Right: Double;

  function Sample(Frame: Double; out Value: Double): Boolean;
  begin
    Result := Edit^.GetEffectTrackValue(Obj^.EffectHandle,SpeedName,Min(Frame,LastFrame),@Value);
    if Result then Value := SpeedValue(Value);
  end;

begin
  if (Time <= 0) or (Capacity <= 0) then Exit(0);
  // 履歴の取得が利用できない呼び出しは現在の速度を定速として評価する。
  Result := Min(Capacity,Time*Current);
  Edit := Video^.Edit;
  Obj := Video^.Object_;
  if (Edit = nil) or (Obj^.EffectHandle = nil) or
    not Assigned(Edit^.GetEffectTrackValue) or (Obj^.FrameE < Obj^.FrameS) then Exit;
  Mode := imSampled;
  Info := Default(TTrackInfo);
  if Assigned(Edit^.GetEffectTrackInfo) and
    Edit^.GetEffectTrackInfo(Obj^.EffectHandle,SpeedName,@Info,SizeOf(Info)) then
  begin
    ModeName := Info.Mode;
    if ModeName = '' then Mode := imConstant
    else if not (Info.Accelerate or Info.Decelerate or Info.TimeControl) then
    begin
      if ModeName = '瞬間移動' then Mode := imSections
      else if ModeName = '直線移動' then Mode := imLinear;
    end;
  end;
  LastFrame := Obj^.FrameE;
  if Mode = imConstant then
  begin
    if Sample(Obj^.FrameS,Left) then Result := Min(Capacity,Time*Left);
    Exit;
  end;
  Sections := 1;
  if (Obj^.Handle <> nil) and Assigned(Edit^.GetObjectSectionNum) and
    Assigned(Edit^.GetObjectSectionFrame) then
    Sections := Max(1, Edit^.GetObjectSectionNum(Obj^.Handle))
  else if Mode in [imSections,imLinear] then
    Mode := imSampled;

  Target := Min(LastFrame+1,Obj^.FrameS+Time*FPS);
  Capacity := Capacity*FPS;
  Sum := 0;
  A := Obj^.FrameS;
  for Section := 0 to Sections-1 do
  begin
    if A >= Target then Break;
    if Section+1 < Sections then
    begin
      B := Edit^.GetObjectSectionFrame(Obj^.Handle,Section+1);
      if (B <= A) or (B > LastFrame) then Exit;
    end else
      B := LastFrame;
    B := Min(B,Target);
    if B <= A then Break;

    case Mode of
      imSections:
        begin
          if not Sample(A,Left) then Exit;
          Sum := Sum+Left*(B-A);
        end;
      imLinear:
        begin
          if not Sample((A+B)/2,Left) then Exit;
          Sum := Sum+Left*(B-A);
        end;
      imSampled:
        begin
          // 1 フレーム内のガウス積分。続きからの描画や逆順でも同じ履歴を評価する。
          F := A;
          while F < B do
          begin
            E := Min(F+1,B);
            M := (F+E)/2;
            Delta := (E-F)*0.288675134594813;
            if not Sample(M-Delta,Left) or not Sample(M+Delta,Right) then Exit;
            Sum := Sum+0.5*(Left+Right)*(E-F);
            if Sum >= Capacity then Exit(Capacity/FPS);
            F := E;
          end;
        end;
    end;
    if Sum >= Capacity then Exit(Capacity/FPS);
    A := B;
  end;
  if A < Target then
  begin
    if not Sample(A,Left) then Exit;
    Sum := Sum+Left*(Target-A);
  end;
  Result := Min(Sum,Capacity)/FPS;
end;

procedure ReadStepSceneFrame(Video: PFILTER_PROC_VIDEO; out Settings: TStepSettings;
  out Pose: TStepPose);
var
  Part: TScenePart;
  FPS, Time, Speed, Rate, Capacity, Travel: Double;
begin
  case KindItem.Value of
    Ord(stHouse):
      begin
        Settings.World.SceneType := stHouse;
        Settings.World.Steps := Round(Limit(HouseStepsTrack.Value,6,48,HouseDefaultSteps));
        Settings.World.Width := Limit(HouseWidthTrack.Value,1.0,3.5,HouseDefaultWidth);
      end;
    Ord(stSchool):
      begin
        Settings.World.SceneType := stSchool;
        Settings.World.Steps := SchoolStepsPerFlight*Floor(Limit(SchoolStepsTrack.Value,
          SchoolStepsPerFlight,SchoolMaxSteps,SchoolDefaultSteps)/SchoolStepsPerFlight);
        Settings.World.Width := Limit(SchoolWidthTrack.Value,1.2,3.5,SchoolDefaultWidth);
      end;
    Ord(stNeighborhood):
      begin
        Settings.World.SceneType := stNeighborhood;
        Settings.World.Steps := Round(Limit(NeighborhoodStepsTrack.Value,6,NeighborhoodMaxSteps,
          NeighborhoodDefaultSteps));
        Settings.World.Width := Limit(NeighborhoodWidthTrack.Value,1.8,6.8,NeighborhoodDefaultWidth);
      end;
    Ord(stSpiral):
      begin
        Settings.World.SceneType := stSpiral;
        Settings.World.Steps := Round(Limit(SpiralStepsTrack.Value,SpiralMinSteps,SpiralMaxSteps,
          SpiralDefaultSteps));
        Settings.World.Width := Limit(SpiralWidthTrack.Value,1.0,1.65,SpiralDefaultWidth);
      end;
    Ord(stEmergency):
      begin
        Settings.World.SceneType := stEmergency;
        Settings.World.Steps := EmergencyStepsPerFloor*Floor(Limit(EmergencyStepsTrack.Value,
          EmergencyStepsPerFloor,EmergencyMaxSteps,EmergencyDefaultSteps)/EmergencyStepsPerFloor);
        Settings.World.Width := Limit(EmergencyWidthTrack.Value,1.0,1.65,SpiralDefaultWidth);
      end;
  else
    Settings.World.SceneType := stShrine;
    Settings.World.Steps := Round(Limit(StepsTrack.Value,6,3000,DefaultSteps));
    Settings.World.Width := Limit(WidthTrack.Value,1.2,8,DefaultWidth);
  end;
  Settings.World.Seed := Round(Limit(SeedTrack.Value,0,999999,2026));
  Settings.World.GrassCount := Round(Limit(GrassTrack.Value,0,2000,DefaultGrass));
  Settings.World.TreeCount := Round(Limit(TreeTrack.Value,0,480,DefaultTrees));
  Settings.World.LanternCount := Round(Limit(LanternTrack.Value,0,80,DefaultLanterns));
  for Part := Low(TScenePart) to High(TScenePart) do
  begin
    Settings.World.Parts[Part].Enabled := PartChecks[Part].Value <> 0;
    Settings.World.Parts[Part].Color := ReadRGB(PartColors[Part]);
  end;
  Settings.EyeHeight := Limit(EyeHeightTrack.Value,0.35,4,DefaultEyeHeight);
  Settings.EyeX := Limit(EyeXTrack.Value,-8,8,0);
  Settings.VanishingX := Limit(VanishingXTrack.Value,-45,45,0);
  Settings.VanishingY := Limit(VanishingYTrack.Value,-45,45,DefaultVanishingY);
  Settings.Direction := sdUp;
  if InRange(DirectionItem.Value,Ord(Low(TStepDirection)),Ord(High(TStepDirection))) then
    Settings.Direction := TStepDirection(DirectionItem.Value);
  Settings.WalkSide := wsLeft;
  if WalkSideItem.Value = Ord(wsRight) then Settings.WalkSide := wsRight;
  Settings.Gait := sgWalk;
  if GaitItem.Value = Ord(sgRun) then Settings.Gait := sgRun;
  Settings.StartOffset := Limit(OffsetTrack.Value,0,3600,0);
  Settings.BobStrength := Limit(BobTrack.Value,0,250,100)/100;
  Settings.Hour := Limit(HourTrack.Value,0,24,DefaultHour);
  Settings.Sky := SkyCheck.Value <> 0;
  Settings.SkyColor := ReadRGB(SkyColor);

  FPS := 30;
  if (Video^.Scene <> nil) and (Video^.Scene^.Rate>0) and (Video^.Scene^.Scale>0) then
    FPS := Video^.Scene^.Rate/Video^.Scene^.Scale;
  Time := Limit(Video^.Object_^.Time,0,1E9,0);
  Settings.Gaze := EvaluateGaze(Time,
    Limit(GazePeriodTrack.Value,MinGazePeriod,MaxGazePeriod,DefaultGazePeriod),
    Limit(GazeXTrack.Value,0,MaxGazeAngleX,DefaultGazeX),
    Limit(GazeYTrack.Value,0,MaxGazeAngleY,DefaultGazeY));
  Rate := StepsPerSecond[Settings.Gait]*StepDepth;
  if Settings.World.SceneType = stSchool then Rate := StepsPerSecond[Settings.Gait]*SchoolStepDepth;
  if Settings.World.SceneType = stSpiral then
    Rate := StepsPerSecond[Settings.Gait]*SpiralTreadDepth(Settings.World.Steps,Settings.World.Width);
  if Settings.World.SceneType = stEmergency then Rate := StepsPerSecond[Settings.Gait]*EmergencyStepDepth;
  Capacity := RouteLength(Settings.World.Steps,Settings.World.SceneType,Settings.World.Width)/Rate;
  Speed := SpeedValue(SpeedTrack.Value);
  Travel := Rate*(Settings.StartOffset +
    IntegratedSpeed(Video,Time,FPS,Speed,Capacity-Settings.StartOffset));
  Pose := StepPose(Settings,Travel);
end;

end.

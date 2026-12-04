unit SYNC_StepScene_FilterPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// メディアオブジェクトの登録と、オブジェクト単位の描画資源を管理する。

interface

uses AviUtl2FilterTypes;

const
  STEPSCENE_REQUIRED_VERSION = 2011600;

// DLL 所有の登録テーブルを返す。ホスト側で解放しない。
function GetStepSceneFilterTable: PFILTER_PLUGIN_TABLE;

implementation

uses
  System.SysUtils, System.SyncObjs, Winapi.Windows, PluginFilterTable,
  StepScene_Settings, StepScene_Parameters, StepScene_Renderer;

type
  TStepSession = class
  private
    FLock: TCriticalSection;
    FRenderer: TSceneRenderer;
  public
    constructor Create;
    destructor Destroy; override;
    // 描画中だけホストのフレーム情報を借用する。RGBA は保持したまま SetImageData に渡す。
    // オブジェクトごとの排他で、画像の転送中に同じキャッシュが上書きされるのを防ぐ。
    function Draw(Video: PFILTER_PROC_VIDEO; Width, Height: Integer): Byte;
  end;

var
  Registered: Boolean;

constructor TStepSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TSceneRenderer.Create;
end;

destructor TStepSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

function TStepSession.Draw(Video: PFILTER_PROC_VIDEO; Width, Height: Integer): Byte;
var
  Settings: TStepSettings;
  Pose: TStepPose;
  Pixels: PPIXEL_RGBA;
begin
  Result := 0;
  FLock.Acquire;
  try
    ReadStepSceneFrame(Video,Settings,Pose);
    Pixels := FRenderer.Render(Width,Height,Settings,Pose);
    if Pixels = nil then Exit;
    Video^.SetImageData(Pixels,Width,Height);
    Result := 1;
  finally
    FLock.Release;
  end;
end;

function StepCreate(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := TStepSession.Create;
  except
    // 失敗時は userdata を設定しない。
  end;
end;

procedure StepDestroy(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    TStepSession(UserData).Free;
  except
    // Delphi 例外を DLL 境界の外に送出しない。
  end;
end;

function StepProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
var
  Width, Height: Integer;
begin
  Result := 0;
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) or
    not Assigned(Video^.SetImageData) then Exit;
  if Video^.Scene <> nil then
  begin
    Width := Video^.Scene^.Width;
    Height := Video^.Scene^.Height;
  end else
  begin
    Width := Video^.Object_^.Width;
    Height := Video^.Object_^.Height;
  end;
  try
    Result := TStepSession(Video^.UserData).Draw(Video,Width,Height);
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_StepScene render: '+E.Message));
  end;
end;

function GetStepSceneFilterTable: PFILTER_PLUGIN_TABLE;
begin
  Result := GetPluginTable;
  if not Registered then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
      '階段演出','SYNC','階段演出 / SYNC_StepScene',StepProcVideo,nil);
    RegisterStepSceneParameters;
    Result^.Func_Create := StepCreate;
    Result^.Func_Destroy := StepDestroy;
    Registered := True;
  end;
end;

end.

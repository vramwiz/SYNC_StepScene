# ライセンスと共通基盤の由来

階段演出（SYNC_StepScene） Copyright (c) 2026 VRAMの魔術師

本体、同梱の Delphi 用 SDK 宣言とフィルターテーブル、配布スクリプトは GNU General Public License v3.0（SPDX: GPL-3.0-only）です。[ライセンス全文](LICENSE)

## 共通基盤

- **SYNC_WeatherFX** から Delphi プロジェクト設定、DLL の公開関数、フィルターテーブル登録、配布の仕組みを継承しました。フィルターテーブルは SYNC_AquaFX、SYNC_ParticleFX、SYNC_Mine を経由した Syncroh2／SYNC_Lyrics 由来の共通基盤です。
- **SYNC_StandFan** の AviUtl2 用 Delphi SDK 宣言を使用し、立体メッシュの構築を参考にしました。
- **SYNC_Escalator** の速度トラック積算を参考にし、自動視線移動の `Motion_Gaze.pas` を流用しました。

本体は Delphi RTL と Windows API を使用します。配布資料のシーン画像は本プラグインの描画結果です。提供された写真や図面は形状の参考に使用し、素材としては同梱していません。

## 対応ソース

v1.0.1 の対応ソースは、配布 ZIP と同じ GitHub リリースから取得できます。[v1.0.1 のソース](https://github.com/vramwiz/SYNC_StepScene/tree/v1.0.1)

# ライセンスと共通基盤の由来

階段演出（SYNC_StepScene） Copyright (c) 2026 VRAMの魔術師

本体と Delphi 用の自作 SDK は GPL-3.0-only です。ライセンス全文は [LICENSE](LICENSE) を参照してください。

- SYNC_WeatherFX から Delphi プロジェクト設定、DLL の公開関数、フィルターテーブル登録処理を継承しました。フィルターテーブル登録処理は SYNC_AquaFX、SYNC_ParticleFX、SYNC_Mine を経由し、Syncroh2／SYNC_Lyrics に由来します。
- SYNC_StandFan の Delphi 用 SDK 定義を使用し、立体メッシュの構築処理を参考にしました。速度トラックの積分は SYNC_Escalator の方式を参考にしました。
- 添付の参道・社殿写真と三面図は形状の参考です。描画用のメッシュはプラグインのコードで生成します。

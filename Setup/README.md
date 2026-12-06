# SYNC_StepScene の配布 ZIP

`make_release_zip.bat` は `SYNC_StepScene.auf2`、README、画像、GPL ライセンス全文、共通基盤の通知を `SYNC_StepScene.zip` にまとめます。AUF2 の製品バージョンとカタログ末尾の項目を照合し、ZIP に収録した AUF2 の XXH3-128 を記録します。

1. [xxHash の Windows x64 版](https://github.com/Cyan4973/xxHash/releases/tag/v0.8.4)の `xxhsum.exe` を `Win64\Dependencies\xxHash-0.8.4\` に置くか、PATH に登録します。明示指定には `-XxhsumPath` を使います。
2. Delphi のプロジェクト設定で製品バージョンを更新し、Win64 の Release 構成でビルドします。
3. `SYNC_StepScene.catalog.json` のバージョン履歴の末尾に、新しい配布バージョンと公開日を追加します。
4. `make_release_zip.bat` を実行します。既定の AUF2 参照先は `C:\ProgramData\aviutl2\Plugin\SYNC_StepScene` です。別の場所は `-ReleaseDirectory` で指定できます。

GitHub Releases に ZIP とカタログ JSON を添付します。

# SYNC_StepScene 作業ノート

## ビルド

- Delphi 37.0 / Win64。IDE では `SYNC_StepScene.dproj` を直接開く。
- プロジェクトルートで `rsvars.bat` を呼び、MSBuild で Debug / Release の両方を実行する。警告0・エラー0と AUF2 の更新を確認し、最後に Release を配置する。

```powershell
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_StepScene.dproj /t:Build /p:Config=Debug /p:Platform=Win64'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_StepScene.dproj /t:Build /p:Config=Release /p:Platform=Win64'
```

全体を再ビルドし、ログを残す場合:

```powershell
New-Item -ItemType Directory -Path Win64\BuildLogs -Force | Out-Null
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_StepScene.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Debug.log;verbosity=normal;encoding=UTF-8"'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_StepScene.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Release.log;verbosity=normal;encoding=UTF-8"'
```

## ビルド後イベントとプロジェクト登録

- 出力先は Debug / Release 共通で `C:\ProgramData\aviutl2\Plugin\SYNC_StepScene\`。DLL を `SYNC_StepScene.auf2` へコピーし、成功後に DLL を削除する。Release では RSM も削除する。
- イベントはコピー元の一行の `copy ... && del ...` を維持する。後続コマンドが `if` の条件内へ取り込まれる `&&if errorlevel ...` の連結へ戻さない。
- DCU は `Win64\Debug\DCU` / `Win64\Release\DCU`。AUF2 の更新時刻・サイズと、DLL / Release RSM が残っていないことを確認する。
- デバッガーホストはコピー元の `.dproj` に合わせ、両構成とも `D:\aviutl2_v2.1.16\aviutl2.exe`。
- ユニット追加時は `.dpr` の `in` と `.dproj` の `DCCReference` を両方更新する。現在の検索パスは `Source\Common`、`Source\Lib`、`Source\Lib\FilterTable`、`Source\Plugin\Filter`。
- 開いている `.dpr` / `.dproj` を外部更新した場合は、IDE で開き直して参照を読み込む。古い内容で保存して追加ユニットの参照を失わないようにする。
- MSBuild 成功と IDE の Code Insight・メッセージ表示は区別する。IDE 内のビルドを未確認なら、確認済みと報告しない。

## コメント・分割・文字コード

- ユニット先頭に目的と責務を書く。
- 公開処理には入力、出力、重要な副作用を記載する。必要に応じて値の単位、状態の有効範囲、所有権、保存対象も明記する。
- ホストの画像・テーブル・項目ポインター、描画バッファ、キャッシュは、誰が保持・解放するかを書く。コードをそのまま言い換えるコメントは避ける。
- 日本語を含む `.pas` / `.dpr` / Windows PowerShell 用 `.ps1` は UTF-8 BOM 付きとし、改行は CRLF にする。
- 1ユニットは約1,500行を目安に責務で分割する。UI・描画・データ処理を分け、フォームの `.pas` と `.dfm` は同じフォルダーへ置く。
- SDK 型の順序・サイズ・配置を変更する場合は公式定義と照合する。ホスト所有ポインターをコールバックの外へ保存せず、DLL 境界へ例外を漏らさない。

## 検査とアプリ操作

- 通常のビルド・検査では AviUtl2 と IDE を起動・操作しない。画面操作はユーザーから明示依頼がある場合に行う。
- 本体を検査する場合は同じ本番 AUF2 を読み込む。検査用の別プラグインは追加しない。
- コピー元プロジェクト、ユーザーの AUP2、他のプラグインは変更しない。

## Setup

- WeatherFX の Setup をコピーした。カタログ、ZIP、配布スクリプトを含む5ファイルは WeatherFX 向けの原本と SHA-256 が一致する。

## 階段演出の実装と検証

- `Source/Common` は、メートル単位の経路と設定、形状生成、地形・植生の配置、社殿などの個別モデル、透視投影と深度描画を担当する。形状は設定変更時に生成し、描画範囲にある区画を使う。静止中の同一条件では前回の RGBA を再利用する。
- `Source/Plugin/Filter` はメディアオブジェクト登録、ホストの速度トラックの積分、描画バッファの引き渡しを担当する。区間移動と直線移動には区間単位の積分を使い、他の移動モードは各フレーム内を評価する。
- `Tests/run_tests.ps1 -ImageDirectory Win64\Verification\ReleaseFrames` で配置済みの Release AUF2 を検証する。Debug も検証する場合は `-PluginPath` で Debug ビルドの AUF2 を指定する。
- 2026-12-04 に Win64 Debug／Release を再ビルドし、両構成とも警告0・エラー0。登録、速度変更、途中停止と再開、逆順シーク、背景の透過、鳥居通過時の近接クリッピング、固定シードと生成数を確認した。検証出力の8枚は両構成で一致した。
- 1080p の Release 構成で30フレームずつ計測した。RGBA 取得込みで38段は平均81.3 ms、3000段は平均58.3 ms。3000段の最初の描画は137.0 ms。計測ケース間の構図と植生密度は異なる。
- [描画プレビュー](Sample/overview.png) と [上りのサンプル映像](Sample/ascent.mp4) は本番 AUF2 の出力。AviUtl2 の実画面での操作と再生は未確認。

## 下りの視線調整

- 下りは消失点Yに画面高さの50%分を補正し、足元の石段から鳥居まで画面に入るようにした。1F の約3.2 mの間に補正をなめらかに解消する。
- Win64 Debug／Release とも警告0・エラー0。標準設定で下りの画面中央寄りに踏面が映り、消失点Yの変更も反映されることを検証した。両構成の確認画像10枚と、変更前後の上りの確認画像7枚がそれぞれ一致した。
- 更新した Release AUF2 を標準の出力先に配置した。確認画像は `Win64/DescentPreview/ReleaseFrames` に出力した。

## 昇降方向と走行時の足運び

- 昇降方向は「上り」「下り」「下り視点」の順。下りは上りと同じ向きのまま経路と上下動を逆順にたどる。下り視点は石段を見下ろす方法を使う。以前の AUP2 で見下ろす構図を使う場合は「下り視点」を選ぶ。
- 走るときは1.75段分の移動距離で足運びの一周期を進める。標準速度は従来と同じで、上下動の最大量を約4割抑えた。
- Win64 Debug／Release とも警告0・エラー0。歩く／走る両方で下りと逆順の上りが同じフレームになること、停止・再開、足運びの周期、上下動の幅を検証した。既存の歩行静止画10枚は変更前および両構成で一致した。更新した Release AUF2 を標準の出力先に配置した。

## 時刻と夜間の灯り

- 「時刻」は 0.0～24.0、初期値は12.0。朝・昼・夕方・深夜の色と点灯量を滑らかに補間する。0.0 と24.0の出力は一致する。
- 時刻はメッシュの再生成条件から分けた。石灯籠と社殿の提灯の光源をワールド座標に置き、各頂点に届く量を区画ごとに保存する。点灯中は近接クリッピングを通した受光量を逆深度で補間する。
- 深夜は環境光を低く保ち、灯りの近くの石段と建材に暖色を残す。「照明」がオフなら石灯籠を描画せず、提灯の発光と周囲への照射を止める。
- Win64 Debug／Release とも警告0・エラー0。両構成の14画像が一致し、変更前と12.0の10画像も一致した。時刻の補間、深夜の明るさ、灯りの周囲への届き方、透過背景を本番AUF2で確認した。
- Release AUF2 を標準の出力先に配置した。比較画像は [時間帯の比較](Sample/time-of-day.png)、深夜の社殿の確認画像は `Win64/LightingReview/ReleaseFrames/14-shrine-midnight.png`。

## 家の階段

- 「種類」で「神社」「家の階段」を選ぶ。家の段数と幅の初期値は15段と1.42 m。各種類の段数と幅を個別に保存する。
- 木の踏み板、白い蹴込み板、側桁と手すりを配置する。上下の踊り場は正面を壁で閉じ、左右に廊下を残す。到着時は廊下の床が見えるよう、視線を少し下げる。
- 家の階段は夜に壁の照明が点灯し、23時30分から翌4時30分までは消灯する。時刻ごとの光は神社と家の階段で個別に評価する。
- Win64 Debug／Release とも警告0・エラー0。上りの逆順で下りを描画すること、上下の正面を壁で遮ること、夜の点灯と深夜の消灯を確認した。両構成の23画像と変更前後の神社14画像はそれぞれ一致した。
- Release AUF2 を標準の出力先に配置した。[描画例](Sample/house-staircase.png)は上り、下り視点、踊り場、夜と深夜の比較。

## 家の階段の踊り場

- 上下とも廊下奥を一面の壁にし、左右の扉と中央の額を少し離して配置した。廊下の左右の端には壁を加えた。
- 上下の踊り場でカメラを左右に向け、背景を透明にした状態でも廊下の端に背景が出ないことを検証した。Win64 Debug／Release とも警告0・エラー0。両構成の23画像と神社の変更前後の14画像はそれぞれ一致した。
- Release AUF2 を標準の出力先へ配置し、[家の階段の描画例](Sample/house-staircase.png)を更新した。

- 上下の扉の枠外寸を0.85 mから0.96 mへ広げた。両方の扉幅を描画結果で確認し、Win64 Debug／Release の検査を通過した Release AUF2 を配置した。

## 学校の階段

- 「学校の階段」は12段ずつの二列の折り返し階段。踊り場に窓と掲示板を置き、階段室に金属手すりを付けた。段数は初期値48段、設定範囲12～240段で、12で割った余りを切り捨てる。幅は階段一列あたりで初期値1.85 m。
- 踊り場では円弧に沿って移動する。視線の角速度を調整して次の階段へ向け、途中で視点の高さが飛ばないようにした。逆再生の下りと足元を見る下り視点は同じ経路を使う。
- Win64 Debug／Release とも警告0・エラー0。踊り場の高さ、折り返し方向、逆再生の一致、端数段数、12段と240段の描画を検証した。両構成の28画像と既存の神社・家の23画像はそれぞれ一致した。
- Release AUF2 を標準の出力先に配置した。[学校の階段の描画例](Sample/school-staircase.png)は上り、踊り場、折り返し、下り視点の比較。

## 学校の踊り場とフロア

- 12段ずつ折り返し、段の高さを0.185 mに調整した。中間の踊り場はフロアから2.22 m上、次のフロアは4.44 m上にある。廊下の天井高は3.18 m。
- 階段の腰壁は勾配に沿って塗り分け、中間の踊り場で窓台と同じ高さに水平につないだ。各階のフロア側に廊下と開口、柱、教室の扉、ロッカー、天井照明を設けた。
- Win64 Debug／Release とも警告0・エラー0。階高、折り返しと逆再生、透明背景で見た廊下の閉じ方を本番AUF2で確認した。両構成の31画像と既存の神社・家の23画像がそれぞれ一致した。
- Release AUF2 を標準の出力先に配置し、[描画例](Sample/school-staircase.png)を更新した。上段は中間の踊り場、下段はフロアの廊下。

## 学校の階段の配色

- 添付写真と実際の階段写真の色を参考に、踏み面と手すりの笠木は黄みのある木色、滑り止めと手すり子はチャコール、腰壁は青みのある灰色を選んだ。窓ガラスは曇天の昼光に近い白に寄せた。[瀬田小学校の階段](https://school.setagaya.ed.jp/seta/weblog/134784618) · [田原小学校の踊り場](https://www.city.oshu.iwate.jp/material/images/group/90/odoriba.JPG)
- Win64 Debug／Release とも警告0・エラー0。両構成の31画像が一致し、神社・家の既存23画像と学校の8画像のアルファも変更前と一致した。Release AUF2 を標準の出力先に配置し、[描画例](Sample/school-staircase.png)を更新した。

## AviUtl2カタログ登録時の共通ルール

1. **概要は35文字以内。** `Setup/*.catalog.json` の `summary` は、JSONのエスケープ表記ではなく実際の表示文字列を数える。機能の詳細や補足は概要に詰め込まず、説明・READMEに記載する。
2. **既存タグを優先する。** [公開カタログの `index.json`](https://github.com/Neosku/aviutl2-catalog-data/blob/main/index.json) で、同じ製品や近い用途に使われているタグの表記を確認し、用途を表すものだけを選ぶ。同義語を重ねたり、製品ごとに新しいタグを量産したりしない。
3. **配布専用フォルダー単位で導入・削除する。** ZIP内を製品専用フォルダーにまとめ、ダウンロード・展開後の配置はフォルダーの `copy` 1件、アンインストールはその専用フォルダーだけを指定する `delete` 1件を基本とする。共有フォルダーや、ユーザー素材・設定を含むフォルダーは一括削除しない。既存パッケージで変更する際は、配布ZIPの配置とセットアップスクリプトの検証条件も確認し、整合しない場合は既存の手順を維持する。

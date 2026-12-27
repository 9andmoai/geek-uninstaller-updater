# geek-uninstaller-updater

[Geek Uninstaller](https://geekuninstaller.com/)（無料のアンインストールツール、Windows用）に、外付けで自動アップデートを足すツールです。

無料版の Geek Uninstaller は、新しい版が出るたびに ZIP をダウンロードして、解凍して、置き換える必要があります。このツールを入れると、**デスクトップのアイコンを開くだけで、新しい版があれば自動で入れ替わってから開きます。**

> [!NOTE]
> 個人が作った非公式のツールです。Geek Uninstaller の開発元（CrystalBit Solutions）とは関係ありません。Geek Uninstaller 本体は同梱せず、公式サイトから直接ダウンロードします。本体の改造もしません。

![更新を確認しているときの画面](images/window.png)

## 入れ方

1. [最新版のページ](https://github.com/9andmoai/geek-uninstaller-updater/releases/latest)から `geek-uninstaller-updater.zip` をダウンロードします。
2. ZIP を右クリックして「すべて展開」を選びます。
3. 展開したフォルダの `setup.cmd` をダブルクリックします。
   - 「Windows によって PC が保護されました」や「発行元を確認できませんでした」と出ることがあります。このツールに署名がないためです。中身を確かめたうえで使う場合は、「詳細情報」→「実行」と進んでください。
4. デスクトップに「Geek Uninstaller」アイコンができます。終わったら、ダウンロードした ZIP とフォルダは消してかまいません。

デスクトップに `geek.exe` がある場合は、それを引き継いで移動します。

## 使い方

デスクトップの「Geek Uninstaller」アイコンを開くだけです。管理者の確認画面は、これまでどおり毎回出ます。Geek Uninstaller 自体が管理者の権限を使うためです。

## しくみ

1. 開くたびに、公式の `https://geekuninstaller.com/geek.zip` の日時とサイズだけを見ます。前回と同じなら、そのまま開きます。
2. 変わっていたらダウンロードして、開発元の正規の電子署名があるか確かめます。改ざんされたものや、別の会社のものは使いません。
3. 新しい版なら入れ替えます。前の版は `old\geek-previous.exe` に1つ残します。
4. ネットにつながらない、署名が合わないなどのときは、いまの版をそのまま開きます。

このツールが通信する相手は geekuninstaller.com だけです（署名を確かめるときに、Windows が証明書の情報を確認しに行くことはあります）。常駐はしません。

## 困ったとき

| 症状 | 対処 |
|---|---|
| 更新されない | `%LOCALAPPDATA%\geek-updater\app\update.log` に理由が残っています |
| 新しい版で不具合が出た | `%LOCALAPPDATA%\geek-updater\old\geek-previous.exe` が1つ前の版です |
| やめたい | `%LOCALAPPDATA%\geek-updater` フォルダと、デスクトップのアイコンを消します |

## 動作環境

Windows 11 で確認しています。Windows 10 でも標準の機能だけで動く作りですが、確認していません。画面の表示は日本語です。

`winget` に慣れている方は、`winget install GeekUninstaller.GeekUninstaller` で入れて `winget upgrade` で更新する方法もあります。

## 開発

- `geek-launcher.ps1`：起動役（更新の確認、入れ替え、起動）
- `setup.cmd` / `setup.ps1`：導入。`setup.cmd -InPlace` とすると、コピーせずこのフォルダのまま使います
- `test/test.mjs`：テスト。公式サイトには触れず、手元の偽サーバーで9通りを確かめます（Node.js が必要）

  ```
  node test/test.mjs <正規の geek.exe> <使い捨てフォルダ>
  ```

`.ps1` は BOM 付き UTF-8 で保存してください。BOM がないと、Windows PowerShell 5.1 で日本語が化けて動きません。

[Claude Code](https://claude.com/claude-code) を使って作りました。作った経緯は [note の記事](https://note.com/9andmoai/n/n627fd28a8dda)に書いています。

## English

Unofficial auto-updater for the free version of Geek Uninstaller on Windows. It adds a desktop shortcut that checks the official `geek.zip` on each launch, verifies the vendor's code signature, replaces `geek.exe` if a newer version is available, then opens it. Geek Uninstaller itself is neither bundled nor modified. Download the ZIP from [Releases](https://github.com/9andmoai/geek-uninstaller-updater/releases/latest), extract it and run `setup.cmd`. The UI is in Japanese.

## ライセンス

[MIT License](LICENSE)（このツールの部分だけ。Geek Uninstaller 本体には開発元の条件が適用されます）

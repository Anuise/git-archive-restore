# 推送到 GitHub

本目錄已經 `git init` 並完成第一個 commit(分支 `main`),接上遠端就能推。

## 1. 在 GitHub 建立空的 repo

到 https://github.com/new,名稱建議 `git-archive-restore`,
**不要**勾選 Add README / .gitignore / license(本地已經有了)。

## 2. 推上去

```bash
cd git-archive-restore
git remote add origin https://github.com/<你的帳號>/git-archive-restore.git
git push -u origin main
```

SSH 版本:

```bash
git remote add origin git@github.com:<你的帳號>/git-archive-restore.git
git push -u origin main
```

## 3. 若有裝 gh CLI,一行搞定

```bash
cd git-archive-restore
gh repo create git-archive-restore --public --source=. --remote=origin --push
```

## 提醒

- commit 的 author 是 `weiss <weisstu@mobagel.com>`;要改用其他身分:
  `git commit --amend --author="Name <mail@example.com>" --no-edit`
- 推送前先確認檔案權限有保留執行位:`git ls-files -s scripts/restore.sh`
  應顯示 `100755`。

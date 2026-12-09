# BrowserPicker

macOS 小工具：點連結時跳出選單，選要用哪個瀏覽器（Chromium 系可選 profile）。
不連網、無自動更新、無第三方依賴，約 500 行 Swift。

## 安裝

```bash
./build.sh --install     # 編譯、ad-hoc 簽章、複製到 ~/Applications
```

然後到 系統設定 → 桌面與 Dock → 預設網頁瀏覽器，選 BrowserPicker。
不想用時改回 Chrome 即可，沒有其他殘留。

## 操作

| 操作 | 效果 |
|---|---|
| 數字鍵 `1`–`9`、`0` / 方向鍵 + Return / 點擊 | 用該瀏覽器（profile）開啟 |
| 加按 `⌥` | 同上，並記住這個網域，下次直接開啟不再詢問 |
| `Esc` / 點到別處 | 取消，不開啟任何東西 |

網域以小寫、去掉 `www.` 比對（`www.GitHub.com` → `github.com`）。
記住的瀏覽器或 profile 已不存在時，會回到選單。

## 設定檔

`~/Library/Application Support/BrowserPicker/settings.json`（可手動編輯，壞掉時啟動會跳警告而不是覆蓋）：

```json
{
  "rules": {
    "github.com": { "bundleID": "com.google.Chrome", "profileDir": "Profile 1" },
    "example.org": { "bundleID": "com.apple.Safari" }
  },
  "hidden": ["com.google.chrome.for.testing"]
}
```

- `rules`：網域 → 瀏覽器（`profileDir` 只對 Chromium 系有意義）。刪掉一行就是取消記住。
- `hidden`：不要出現在選單的 bundle id。

## Chrome / Brave profile

profile 清單讀自各瀏覽器的 `Local State`。macOS 會擋下其他 App 讀取這個檔案；
被擋時選單底部會出現橘色警告，瀏覽器仍可選但不展開 profile。
到 系統設定 → 隱私權與安全性 → 檔案與檔案夾（或 App 資料）允許 BrowserPicker 後即可。

## 開發

```bash
swift test      # PickerCore 單元測試
./build.sh      # 產出 build/BrowserPicker.app
```

`PickerCore`：規則儲存、網域正規化、Chromium profile 解析（可測試的純邏輯）。
`BrowserPicker`：AppKit 外殼（接收連結、選單面板、開啟瀏覽器）。

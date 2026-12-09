# BrowserPicker

macOS 小工具：點連結時跳出選單，選要用哪個瀏覽器（Chromium 系可選 profile）。
不連網、無自動更新、無第三方依賴。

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

## 學習選擇

學習預設開啟，只記錄在選單中手動選擇的網域與瀏覽器／profile。最近 10 次選擇中，同一選項至少出現 3 次且占比至少 80%，之後會自動開啟；手動規則優先。
按住 `⇧` 點連結可略過規則和學習、重新選擇；請保持按住直到選單出現。
設定視窗可關閉學習、忘記個別網域、轉成規則或清除全部。

紀錄只保存在 `~/Library/Application Support/BrowserPicker/history.json`，包含網域、選擇和時間，不含網址路徑或查詢參數。每個網域最多保留 10 筆，最多保留 500 個網域；不會上傳。關閉學習不會自動刪除既有紀錄。

## 設定視窗

不帶連結啟動 BrowserPicker（Spotlight、Raycast、Finder 開啟，或在它執行時再開一次）會出現設定視窗：
新增、修改、刪除網域規則，以及從選單隱藏不想要的瀏覽器。有效的變更會立即寫入設定檔；
格式錯誤或網域重複時顯示紅字，該次變更不會寫入。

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

- `rules`：網域 → 瀏覽器（`profileDir` 只對 Chromium 系有意義）。`*.example.com` 比對所有子網域（不含 `example.com` 本身）；完全相符優先，其次是最具體的萬用字元。
- `hidden`：不要出現在選單的 bundle id。

## Chrome / Brave profile

profile 清單讀自各瀏覽器的 `Local State`。macOS 會擋下其他 App 讀取這個檔案；
被擋時選單底部會出現橘色警告，瀏覽器仍可選但不展開 profile。
到 系統設定 → 隱私權與安全性 → 完整磁碟取用權，加入並開啟 `~/Applications/BrowserPicker.app` 即可。
`./build.sh` 會用本機自簽憑證「BrowserPicker Local」簽章（先跑一次 `./create-signing-cert.sh` 建立），授權綁在憑證上，重新編譯後不需重新授權。
沒有這張憑證時會退回 ad-hoc 簽章，每次編譯都會被系統視為新 App，需要重新授權。

## 開發

```bash
swift test      # PickerCore 單元測試
./build.sh      # 產出 build/BrowserPicker.app
```

`PickerCore`：規則儲存、網域正規化、Chromium profile 解析（可測試的純邏輯）。
`BrowserPicker`：AppKit 外殼（接收連結、選單面板、開啟瀏覽器）。

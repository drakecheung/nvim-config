# nvim-config — Agent Guidelines

本 repo 是個人終端開發環境設定（nvim ＋ tmux ＋ ghostty），與 `opencode-config` 平級自治。

## 讀取順序（每個 session 的起點）

1. **本檔** —— agent 工作規則。
2. **`SKELETON.md`** —— 方法論契約（通則：原則、檔案地圖、md 檢查步驟、同步儀式）。本檔引用它。
3. **`GOTCHAS.md`** —— 本 repo 的專案級教訓（坑與其行動）。
   動 `ghostty.conf`／`tmux.conf`／`vimrc.lua`／`nvim.d/**`／`bin/**` 之前，先讀對應節。
4. **`opencode-config` 的 `playbooks/gotchas.md`（跨案坑）、`playbooks/shortcuts.md`（有前提的繞道）、`playbooks/design-language.md` 與 `playbooks/design-framework.md`（設計理念與守則）、`experience/`（實測經歷）** —— 跨專案通則（tmux 擴展鍵、design language、報告格式等）。本 repo 不重述。

## 分工（一條規則只有一個家）

| 住處 | 放什麼 |
|---|---|
| `SKELETON.md` | 方法論契約（原則／檔案地圖／同步儀式）；跨案**骨架**同版，本地增補以 `❗本 repo 增補` 標記 |
| `AGENTS.md`（本檔）| agent 工作規則、協定、驗證方式（**引用 `SKELETON.md`**）|
| `GOTCHAS.md` | 專案級坑與其行動（「遇到 X 就做 Y」）；**只由本檔引用** |
| `opencode-config` 的 `playbooks/`、`experience/` | 跨專案通則（守／攻／經歷／設計） |

**不要把坑寫進本檔，也不要把規則寫進 `GOTCHAS.md`** —— 兩處各寫一份必然漂移。

## 規則

### 驗證（動手前／收工前）

- **改設定檔後必驗**：`tmux source-file ~/.tmux.conf` 要**零錯誤**（tmux 3.8 對未知旗標／選項會直接報錯）；沒有 server 時先開拋棄式 server 再載入驗證。
- **改腳本後必驗**：`bash -n <script>`。
- **行為斷言要有量測**：設定值查 `tmux show-options -gv <opt>`；端到端／渲染行為用**拋棄式 server**（`tmux -L <name> -f /dev/null new-session -d`）或 **pixel／游標量測**。「看起來」不算證據。
- **交付前**：`git status` 確認沒夾帶無關檔案；`git diff --stat` 逐檔看。

### commit 紀律

- **提議時機**：依 `SKELETON.md` #原則 的「commit 是 reset-safe checkpoint」主動提議（含建議 message）；提議前先跑 `SKELETON.md` 的 md 檢查步驟。
- **訊息內容、路徑核對與 push 前確認**：依全域規則檔（`~/.config/opencode/AGENTS.md`）的 `#[Commit 訊息協議]` 與 `#[推送確認協議]`；本檔不重述。

### 主機專屬設定的邊界

- **repo 只放共享結構與可直接用的預設**：色盤、字型、字級、主機路徑等「依主機而異」的值走 overlay，不改 tracked 檔。
- **overlay 在 repo 之外**（所以調偏好不會弄髒 git）：tmux `~/.tmux.local.conf`、nvim `~/.config/nvim/local.lua`；ghostty 的載入線尚未建立 —— `config-file` 已於本機實測（Ghostty **1.4.0**）：**會展開 `~`**，且**指向不存在的檔案時靜默略過**（`rc=0`、無訊息），故補線時要用 `ghostty +list-keybinds` 驗覆寫是否真的出現。
- **載入線必須在檔尾**：tmux 是 `run-shell` 內 `source-file -q "$HOME/…"`（`source-file` 本身不展開 `~`／`$HOME`，見 `GOTCHAS.md` #設定重載與 binding 的兩個硬要求），nvim 是 `vimrc.lua` 末尾的 `dofile`。
- **收工前跑 `bin/config-audit`**（唯讀）：外來絕對路徑、載入順序、overlay 能否載入、耦合值是否一致、`install.sh` 的兩種守衛（目錄建立、tmux 重載）有沒有退回舊寫法。
- **配色是一組**：ghostty palette／tmux theme 色階／nvim colorscheme／fzf 色必須一起改；只改一處會得到「半套主題」且**不會報錯**。

### 環境假設

- tmux **3.8**（source build，`/usr/local/bin/tmux`）；nvim **v0.12.6**（appimage）。
- node 以 `node -v` 實測為準（本機 2026-10-27：**v24.22.1**，nvm 管理，`process.release.lts` = `Krypton`；nvm 內另有 20.20.2／24.16.0）；門檻是 `puppeteer` 26 要求 **≥ 22.12**：使用中的 v24.22.1 與 v24.16.0 過關，20.20.2 不過（切到它時 `install.sh` 會中止）。`install.sh` 安裝時就用 `sort -V` 比對，低於門檻直接中止，不留到執行期才炸。
- shell `/usr/bin/zsh`（`tmux show-options -gv default-shell` 亦為此）。
- **主機 `drake-achk`**（`systemd-detect-virt` = `none`，非容器）：`~/.tmux.conf`、`~/.config/ghostty/config.ghostty`，以及 `~/.config/nvim` 的 `init.lua`／`lua`／`ftdetect`／`ftplugin`／`snippets`／`syntax` 是 symlink 進本 repo；`~/.config/nvim/local.lua`（主機 overlay）、`plugin/`（packer 產物）、`tmp/` 是本機真檔。
- **`ghostty` 已安裝並生效**（**1.4.0**，`/usr/local/bin/ghostty` → AppImage，由 `bin/ghostty-appimage` 管理）：apt 在 noble 上永遠到不了 1.4（GTK 4.18 門檻，見 `GOTCHAS.md` #Ghostty 版本升級：noble 的 GTK 門檻與 AppImage 路線）。`ghostty +list-keybinds` 可見 repo 的覆寫（`ctrl+shift+l=csi:108;6u` 等）。
- **換到 ChromeOS Crostini（無 `ghostty`）時**：`ctrl+shift+l` 收不到 shift（見 `GOTCHAS.md` #鍵位分工：為什麼是這幾顆鍵（三層歸屬））→ 用 `ctrl+alt+l`。
- 任何探針一律用**拋棄式 server**（`tmux -L <name>`），不要污染現行 server。
- popup 外觀的可覆寫通道：`FZF_PTR`（pointer，預設 `🢖`）、`FZF_SELBG`（highlight 底，預設 `#1f1a1a`）。

### 禁忌

- **不把坑寫進本檔**（坑屬 `GOTCHAS.md`）、**不把工作規則寫進 `GOTCHAS.md`**、**不把方法論寫進 `AGENTS.md`**（屬 `SKELETON.md`）。
- **不用推定代替量測**：沒量到的行為不寫進 md、不當結論交付。

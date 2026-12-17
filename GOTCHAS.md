# GOTCHAS — nvim-config

本 repo 的**專案級教訓**：踩過的坑，以及遇到它時該做什麼。

**讀取時機**（任一成立就先讀對應節，不要憑印象動手）：

- 升級 `nvim`／`tmux`
- 改 `ghostty.conf`／`tmux.conf`／`vimrc.lua`／`nvim.d/**`
- 改 `bin/**` 腳本，或接到「按了沒反應／顏色變怪／popup 一閃即關／pane 叫錯」的回報

> **規則本體在 `AGENTS.md`**；本檔只放「坑與其行動」，不重述規則。
> **跨專案通則不在這裡** —— 它們住 opencode-config 的 `playbooks/gotchas.md`（跨案坑）與 `playbooks/shortcuts.md`（有前提的繞道；報告格式見其 `## reporting` 分節），設計理念與守則住 `playbooks/design-language.md` 與 `playbooks/design-framework.md`。

---

## 升級後必做（每一步都會靜默失敗）

依序執行，跳過任一步都不會報錯，只會在之後某個時刻以奇怪症狀出現。

1. **裝 `tree-sitter` CLI** —— 否則 `:TSUpdate` 只下載、不編譯，舊 `.so` 留著，query 之後才炸（例：`Invalid field name operator`）。
   ```bash
   npm install -g tree-sitter-cli --prefix ~/.local   # 確認 ~/.local/bin 在 PATH
   ```
2. **重建全部 parser**：`:TSUpdate`（若 plugin 先更新了 query 而 parser 沒重建，見 #nvim-treesitter `main` 分支：`configs` 模組已消失（靜默失效） 的「第四個陷阱」）
3. **掃棄用 API**：`:checkhealth vim.deprecated` → 對照 #nvim 0.12 遷移
4. **重啟 nvim**，確認零 startup error
5. **改了 tmux binding 就重載 tmux** → #設定重載與 binding 的兩個硬要求
6. **跑 `bin/deps-audit`**（唯讀）：確認 plugin 未落後（標 `needs fetch` 者要先 `git fetch` 才能判定）、config `require` 的模組全部解析成功、npm 安裝樹與 `package-lock.json` 一致
7. **跑 `bin/config-audit`**（唯讀）：確認沒有絕對家目錄路徑、overlay 載入線仍在檔尾、overlay 載得起來、`install.sh` 沒有「存在才做」的目錄守衛、tmux 重載有 server 守衛

## nvim 0.12 遷移

**總原則：加 alias，不要改 plugin 原始碼。** plugin 的改動會被 `:PackerSync` 抹掉。

### 棄用 API 對照表（唯一一份，其他處只指向本節）

放在 `vimrc.lua` 頂部：

```lua
vim.tbl_islist = vim.islist
vim.tbl_flatten = function(t) return vim.iter(t):flatten():totable() end
```

| 舊 | 新 |
|---|---|
| `vim.tbl_islist(t)` | `vim.islist(t)` |
| `vim.tbl_flatten(t)` | `vim.iter(t):flatten():totable()` |
| `vim.lsp.with(h, opts)` | 手寫 wrapper → #LSP 專屬細節 |
| `nvim-treesitter.ts_utils` | 內建 `vim.treesitter.*` → #LSP 專屬細節 |
| `require('vim.highlight').on_yank(opts)` | `vim.hl.on_yank(opts)` |

**為什麼用 alias 而非逐個改 caller**：packer、bufferline、nvim-cmp、plenary、schemastore 都還在呼叫 `vim.tbl_islist`；改 caller 既脆弱又會被下次 `:PackerSync` 清掉，一行 alias 一次性解決。

### LSP 專屬細節

- `vim.lsp.with()` 已棄用；替代**不是** `vim.lsp.config()`（那是設定 server 用的），而是手寫 wrapper：
  ```lua
  vim.lsp.handlers["textDocument/hover"] = function(err, result, ctx)
    vim.lsp.handlers.hover(err, result, ctx, { border = "rounded" })
  end
  ```
- `lspconfig.setup` → `vim.lsp.config(server, {...})` 宣告 ＋ `vim.lsp.enable(server)` 啟用；keymap 改用全域 `LspAttach` autocmd（取代逐 server 的 `on_attach`）。Mason 只裝 binary，`mason-lspconfig.setup` 不再帶 `handlers`。
- `ts_utils` 移除：`ts.get_node_at_cursor()` → `vim.treesitter.get_node({ bufnr = 0 })`，但它在 0.12 **可能回 nil**；較穩的是 `root:named_descendant_for_range(row-1, col, row-1, col)`。`ts.get_node_text(node)` → `vim.treesitter.get_node_text(node, bufnr)`。
- capabilities 用 `require("cmp_nvim_lsp").default_capabilities()`，傳進 `vim.lsp.config()`。

### nvim-treesitter `main` 分支：`configs` 模組已消失（靜默失效）

**症狀**：啟動零錯誤，但 `.js`／`.py` **完全沒有 tree-sitter 高亮**，indent 也沒套用。畫面上仍有顏色（Vim regex syntax），所以看不出來。

**根因（兩層，缺一不可）**：

1. `main` 分支（nvim 0.12 必需）**已移除 `nvim-treesitter.configs`**。舊設定開頭 `pcall(require, "nvim-treesitter.configs")` 失敗 → 整份設定 `return`，`ensure_installed`／`highlight`／`indent` 全部沒生效。
2. `TS.setup()` 現在**只設定 parser 安裝路徑**，不註冊 autocmd、不開高亮。高亮與 indent 要自己接。
3. 附帶陷阱：`main` 分支把 query 放在 `<plugin>/runtime/queries/`；packer 安裝時 `runtime/` **不在 `runtimepath`** → `queries/{highlights,indents}.scm` 解析成 `nil`，即使接了 autocmd，indent 仍會靜默失效。

**為何不能只靠 nvim 0.12 原生**：原生只覆蓋**內建 parser**（`lua`、`vim`…）。實測 `.js` → `attached=false`（parser 存在，但沒人呼叫 `vim.treesitter.start`）。

**修法**（現值見 `nvim.d/my/treesitter.lua`）：

```lua
vim.opt.rtp:append(plugin_dir .. "/runtime")        -- ① query 才找得到
require("nvim-treesitter").setup {}                 -- ② 不是 .configs
vim.api.nvim_create_autocmd("FileType", {           -- ③ 高亮 ＋ indent 自己接
  callback = function(ev)
    local lang = vim.treesitter.language.get_lang(vim.bo[ev.buf].filetype)
    if vim.treesitter.language.add(lang) == nil then return end
    pcall(vim.treesitter.start, ev.buf)
    vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end,
})
```

**兩個量測陷阱**（我自己踩過）：

- `require("nvim-treesitter").indentexpr()` **直接呼叫一定回 0** —— 它讀 `v:lnum`，而 `v:lnum` 只在 Vim 求值 indentexpr 時才有值。要驗證必須 `normal! ==` 後看行首縮排。
- 驗高亮看 `require("vim.treesitter.highlighter").active[buf]`，不要看畫面顏色。

**javascript 例外**：不套 treesitter indent（原設定即如此：`indents.scm` 對 embedded SQL 失效），保留 Vim 的 `GetJavascriptIndent()`。

**第三個陷阱：兩套 parser store 會互相覆蓋（2026-11-03 實測）**

- 現場：`<plugin>/parser/*.so`（2025-09 建的）與 `stdpath('data')/site/parser/*.so`（`nvim-treesitter` main 的安裝位置）同時存在。舊 store 的 grammar 落後於 plugin 內建的 queries → 開檔時 `highlighter.lua` 拋 `Query error … Invalid node type "property"`（實際受害：`editorconfig`，同類共 36 個語言 ＋ 6 個 `indents.scm`）。
- 判別法（可重複跑）：逐個 `*.so` 做 `vim.treesitter.language.add(lang)`，再 `pcall(vim.treesitter.query.get, lang, "highlights"/"indents")`；失敗的語言就是 grammar 與 query 漂移。
- 修法：**只留一個 store** —— 把 `<plugin>/parser/*.so` 併回 `site/parser/`（同名者保留較新的），再 `rmdir` 舊目錄；之後 `:TSUpdate` 也只會寫同一個地方。實測收斂後 312 個 parser、`highlights` 與 `indents` 失敗數皆為 0。
- 收尾必驗：`ls <plugin>/parser | wc -l` 必須**連目錄都不存在**。2026-11-03 第一次整併後仍留 4 個檔（`c`／`cpp`／`html` 是 2025-09 舊版、`lua` 與新版位元組相同）—— 因為整併只搬「舊目錄獨有」的檔，**同名者原地不動**，於是「兩套 store」其實沒消滅。判準不能只看 `broken=0`。

**驗證方法本身的三個假象（2026-11-03 實測，會產生假通過）**：

- `nvim --headless -c 'lua …'` 把多行腳本塞進一行會被**截斷**：迴圈跑 0 次，卻照樣印出「0 失敗」。多步驟驗證要寫成檔案再 `-c 'luafile /tmp/x.lua'`。
- `nvim --headless -l script.lua` **不載入使用者 config**（實測 `number`／`expandtab` 皆 `false`）→ filetype 偵測、`FileType` autocmd、treesitter 接線全部不生效。需要 config 的驗證一律用 `-c 'luafile …'`。
- 強制 `set filetype=<lang>` 會製造**假陽性**：對 nvim 不會自動偵測的語言（`.glimmer`、`.re`）硬設 filetype，會踩到上游 Vim 的 `syntax/glimmer.vim: E121: Undefined variable: b:current_syntax`，或空 buffer parse 拋 `languagetree.lua: attempt to index field '_parent' (a nil value)`。實際檔案（`ft` 為空、沒有 parser 被觸發）並無這些症狀 → 不要為了這兩個語言去改設定。

**第四個陷阱：plugin 先更新 queries，`TSUpdate` 卻判定「不用重建」（2026-12-02 實測）**

- 現場：`nvim-treesitter` 快轉 15 個 commit 後，`faust` 的 `highlights.scm` 用到新的 node type `unary_number`；開該檔得到 `Query error … Invalid node type "unary_number"`。同一次掃描的其餘 311 個 parser 全數通過。
- 為何 `:TSUpdate` 沒修：它比對 `site/parser-info/<lang>.revision`，該語言的上游 revision 沒變 → 直接跳過、不重建 `.so`；但 query 是 plugin 帶的，已經先變了。
- 修法：`rm site/parser/faust.so site/parser-info/faust.revision`，再 `:TSInstall faust`（headless 用 `-c 'TSInstall faust' -c 'sleep 30'` 等它下載編譯）。
- 掃描法：逐個 parser 做 `pcall(vim.treesitter.query.get, lang, 'highlights'/'indents')`；**只有 pcall 失敗算壞**，回 nil 但 `query.get_files` 為空是「該語言沒有 query」，屬正常。⚠️ `vim.fn.globpath(dir, '*.so', false, true)` 會被 `'wildignore'` 過濾成 0 筆 —— 第 3 個參數要傳 `true`（`nosuf`）才數得到 312 個 parser；「0 個 parser、0 個失敗」是假通過。

**`html_tags` 沒有 parser 是正常的**：它在 `parsers.lua` 只有 `readme_note = 'queries required by html, astro, vue, svelte'`、沒有 `install_info` —— 是純 query 套件（給 html／astro／vue／svelte `; inherits: html_tags` 用），本來就沒有 grammar。判準：`queries/<lang>/` 存在但 `site/parser/<lang>.so` 不存在 ≠ 壞掉。

**`stdpath('data')/site/` 三個目錄各司其職**：`site/parser/` 放 grammar（nvim 從 `rtp/parser/<lang>.so` 載入；nvim-treesitter `main` 刻意編到這裡，與 plugin 解耦，plugin 更新不會弄掉 parser）；`site/parser-info/*.revision` 是 `:TSUpdate` 判斷「要不要重編」的版本記錄；`site/queries/<lang>` 若是指回 `<plugin>/runtime/queries/<lang>` 的 **symlink**，內容與 plugin 完全相同 → 冗餘、無漂移、可留。

### packer 的兩個非互動陷阱

**① `:PackerClean`／`:PackerSync` 的移除步驟會走 `vim.fn.confirm`** —— 非互動（headless、腳本）下拿不到回答就**直接跳過**：指令回報成功、輸出乾淨，但 plugin 目錄還在，`packer_compiled.lua` 也還引用它。

```bash
ls ~/.local/share/nvim/site/pack/packer/start/<plugin>          # 目錄還在？
grep -c '<plugin>' ~/.config/nvim/plugin/packer_compiled.lua    # 還被引用？
```

修法（依序）：

```bash
rm -rf ~/.local/share/nvim/site/pack/packer/start/<plugin>
nvim --headless -c 'PackerCompile' -c 'sleep 3' -c 'qa!'
grep -c '<plugin>' ~/.config/nvim/plugin/packer_compiled.lua    # 應為 0
```

**② `:PackerCompile` 是非同步寫檔** —— `nvim --headless +PackerCompile +qa` 會在寫入前就退出，`packer_compiled.lua` 的 mtime 不變，看起來像「沒生效」。一律用上面的 `-c 'PackerCompile' -c 'sleep 3'` 形式，並以 **mtime ＋ `grep -c`** 驗證，不要看指令有沒有報錯。

> `packer_compiled.lua` 住 `~/.config/nvim/plugin/`（**不在本 repo**；`~/.config/nvim` 只有 `init.lua`／`lua`／`ftdetect`／`ftplugin`／`snippets`／`syntax` 是指向 repo 的 symlink，`local.lua`／`plugin`／`tmp` 是本機真檔）。

## tmux 3.8

### `theme` 選項造成「偏白」

**症狀**：升 3.8 後，未被 config 顯式指定的顏色變偏白（最明顯是 popup 與 display-panes 邊框）。

**原因**：3.8 新增 server 選項 `theme`（`detect`｜`terminal`｜`light`｜`dark`），預設 `detect` 會依終端挑主題；未指定顏色改吃「主題色名」（`themedarkgrey` 等），逐名對應 `dark-theme-*`／`light-theme-*`。受影響預設：`popup-style`、`popup-border-style`、`menu-style`、`display-panes-border-style`。

**修法**：`set -s theme dark` ＋ 指定 `dark-theme-{black,dark-grey,light-grey,white}`；或 `set -s theme terminal`（沿用終端 ANSI 色＝3.7 以前行為）。可用色共 10 個（black/white/light-grey/dark-grey/green/yellow/red/blue/cyan/magenta）。

**驗證**：先在「會用到該色」的地方用**極端值**（如 `colour24`）確認管線有通，再收斂到目標值 —— 否則微調幾階根本看不出來。

**受影響的預設（皆吃主題色）**：`popup-style=bg=themedarkgrey,fg=themewhite`、`popup-border-style=bg=themedarkgrey,fg=themelightgrey`、`menu-style=bg=themedarkgrey,fg=themewhite`、`display-panes-border-style=bg=themedarkgrey,fg=themelightgrey`。色名（`themeblack`／`themedarkgrey`／`themelightgrey`…）逐名對應到 `dark-theme-dark-grey` 之類的 server 選項，共 10 名。

**本 repo 現值**：`set -s theme dark` ＋ `dark-theme-black=colour232`、`dark-theme-dark-grey=colour238`、`dark-theme-light-grey=colour250`、`dark-theme-white=colour255`。

### `display-panes` 由 overlay 變成 per-pane mode

3.8 的 commit `1a02c9957c` 把 display-panes 從 overlay 改成 **panes-mode**：**不想用 mode 就等於不能用這個指令**。

- `-b`（非阻塞）被移除 → 舊 binding 會噴 `unknown flag -b`。3.8 旗標：`[-kNZ] [-d duration] [-s source-window] [-t target-pane] [template]`。
- **為何會 resize**：不給 `-Z` 時會 `window_zoom(wp)`（把 window 佈局換成只有該 pane），被放大的 pane 收 SIGWINCH → 全螢幕 TUI 會重排一次（shell 幾乎無感）。實測：`p0` 由 50x24 → 100x24，結束後還原。

| 旗標 | 外觀 | pane 尺寸 |
|---|---|---|
| 不給 `-Z` | 1:1 全版面 + 編號（像舊 overlay）| 會被 resize 兩次 |
| `-Z` | 整個 window 被縮圖塞進單一 pane | 不變 |

- **殘留 mode 的 bug**（upstream #5715）：panes-mode 屬 **pane** 而非 window → 每次切 pane 都新開一個、舊的不關。建議先退出：
  ```tmux
  bind-key -n M-J if-shell -F '#{==:#{pane_mode},panes-mode}' 'send q' \; select-pane -t :.- \; display-panes
  ```
- 3.8 沒有「直接 overlay」可用：upstream 明言要移除 overlay，剩下的 popup/menu 是單框且不透明，無法在各 pane 上分別作畫。

**原始碼位置**：實作在 `window-panes.c`（3.8 已刪 `cmd-display-panes.c`）。`window_panes_init` 把 `data->screen` 初始化成**目標 pane 的尺寸**；不給 `-Z` 時呼叫 `window_zoom(wp)`（原佈局存進 `saved_layout_root`）；pane 變大後由 `window_panes_resize()` 把畫布 resize 成整個 window，才能 1:1 重畫全部 pane。

### 設定重載與 binding 的兩個硬要求

tmux server 把 config 留在記憶體 → 改 `tmux.conf` 必須 `source-file` 才生效。

| 改了什麼 | 要重載？ |
|---|---|
| `tmux.conf` 的 binding | ✅ `source-file` |
| **移除** binding | ✅ `source-file` **不會**移除它 → 另跑 `tmux unbind-key -n <key>` |
| `bin/` 新增腳本 | ❌（PATH 已含）|
| 重新命名腳本（binding 引用舊名） | ✅ |
| `.zshrc`／`.bashrc` 的 PATH | ✅ 重啟 tmux server |

❗ **`source-file` 只加不減**（3.8 實測）：把 `bind-key -n C-M-v …` 從 `tmux.conf` 刪掉再 `source-file`，回傳 0、零錯誤，但 `list-keys` 仍看得到舊 binding —— 因為 server 的 key table 是累加的，config 只是重播一次。要真的拿掉必須顯式 `tmux unbind-key -n C-M-v`（下次 server 重啟才會自然消失）。

**兩個硬要求**：

1. **binding 的路徑在執行期必須是絕對路徑**。`run-shell` 用的是 **tmux server 啟動時的 PATH**，未必等於你 shell 的，所以不能靠 PATH 找腳本：
   ```tmux
   # 脆弱：bind-key -n C-o run-shell "toggle-opencode"
   bind-key -n C-o run-shell "#{@nvc_bin}/toggle-opencode '#{window_id}'"
   ```
   `@nvc_bin` 由 `tmux.conf` 開頭一段 `run-shell` 先從 `~/.tmux.conf` 的 symlink 反推 repo 目錄，再依序 fallback `$HOME/drake/nvim-config`、`$HOME/drakecheung/nvim-config`、`$HOME/nvim-config`；每一站都以 `bin/toggle-opencode` 可執行為命中標記 —— 換機器不必改檔。實測：拋棄式 server 載入後 `show-options -gv @nvc_bin` 得到該 repo 的 `bin`。
2. **`'#{window_id}'` 是必要參數，不是裝飾**。沒有 target 時，toggle 內部的 `tmux display-message -p '#{window_id}'` 會對到「最活躍 client」→ 可能讀到別的 session 的 window → stash/restore 指錯 void session。

**查 binding**：`tmux list-keys | grep C-o`。❗ `list-keys` **沒有 `-n` 旗標**（tmux 3.7b 會回 `unknown flag`）。

**驗證選項值的陷阱**：`tmux show-options -g | grep <option>` **不是**可靠驗證 —— `show-options` 只列**非預設值**；`allow-passthrough` 更極端，即使設成非預設的 `on`，它**也不會出現在清單裡**（3.7b 實測 0 命中）。要 query 值一律用 `show-options -gv <option>`；要驗「config 那一行到底有沒有生效」，用**拋棄式 server**：

```bash
tmux -L probe -f /dev/null new-session -d
tmux -L probe set -g <option> <非預設值>
tmux -L probe source-file ~/.tmux.conf
tmux -L probe show-options -gv <option>   # 應回到 config 的值
tmux -L probe kill-server
```

**`source-file` 不展開路徑變數（3.8 實測）**：`source-file -q ~/x.conf` 與 `source-file -q '$HOME/x.conf'` 都回 **0、零錯誤，但什麼都沒載入**（另一支 server 查 `show-options -gv <opt>` 查不到）。只有「shell 已展開的絕對路徑」有效 → 主機專屬 overlay 的載入行必須包 `run-shell` 讓 shell 先展開：

```tmux
run-shell 'tmux source-file -q "$HOME/.tmux.local.conf"'
```

配套兩個已量測的性質：① `-q` **只吞「檔案不存在」**，overlay 內壞行仍 `rc=1` 且印 `invalid option`（不會靜默）；② `run-shell` 在 config 解析**之後**才執行 → overlay 能覆寫前面的 `set`，但**不能移除**已綁的鍵（`source-file` 只加不減）。

## 按鍵傳遞（terminal → tmux → pane）

> 本節只記本 repo 的實作值（設定行、位元組、腳本名）；跨案原理（四層與重編碼、二分定位）→ opencode-config 的 `playbooks/gotchas.md` 的 `## tmux`。

### `Ctrl+Shift+L` → opencode reset-session

**症狀**：在 opencode pane 按 `Ctrl+Shift+L`，得到**普通新 session**，不是 reset-session。

**根因**：`Ctrl+Shift+字母` 在 legacy 編碼**沒有位置**（`Ctrl+L` = 單一位元組 `0x0C`，shift 無處編碼），只能用 kitty 協議 CSI-u 表達（`ESC[108;6u`）。實測鏈路：

```text
Ghostty      需明確指定才會送 ESC[108;6u        （keybind=csi:108;6u）
tmux         解得成 C-S-l                        ✅ shift 到這裡還活著
tmux → pane  pane 回報 VT10x（未開擴展鍵）→ 重編碼成 0x0C   ❌ shift 死在這裡
opencode     收到 0x0C → 命中內建 session_new    → 開普通新 session
```

**修法（兩層，缺一不可）**：

1. `ghostty.conf`：`keybind = ctrl+shift+l=csi:108;6u`
2. `tmux.conf`：root binding `C-S-l`，用 `if-shell` 判斷焦點 pane 是否 opencode：
   - 是 → `send-keys -H 1b 5b 31 30 38 3b 36 75`（CSI-u 原樣灌進 pane）
   - 否 → `send-keys -H 0c`（維持舊行為，不搶鍵）

**為何不用 `extended-keys`**：`on` 無效（opencode 從不請求，所有 pane 恆為 `VT10x`）；`always` 技術上可行但**全域生效、無法 per-window**，且所有程式的修飾鍵回報方式一起改變（shell 會收到 escape 序列而非 legacy 位元組）；且 `extended-keys-format` 預設是 `xterm`，還得額外改成 `csi-u`。兩層 surgical 修法的爆炸半徑小得多。

**殘留風險**：① 兩層耦合 —— 任一層被移除會**靜默**退回「開普通新 session」（兩個檔案都有註解註明）；② `send-keys -H` 的位元組是硬編碼 CSI-u，opencode 若改鍵位解析方式要跟著改。

> 完整診斷順序與原理（含 `Ctrl+Tab` 的變體）→ opencode-config 的 `playbooks/gotchas.md` 的 `## tmux` 分節（「按鍵沒到：先分層定位，不要在 app 端猜」）。

> `extended-keys-format` 預設**實測為 `xterm`**（`^[[27;6;108~`），不是 opencode 認得的 csi-u —— 用 `always` 還得額外改 format。

### 鍵位分工：為什麼是這幾顆鍵（三層歸屬）

分工原則：**一個動作只由一層持有** —— terminal（Ghostty）／multiplexer（tmux）／app（opencode）。
跨層轉譯（terminal 編碼 → tmux 直通 → app 解讀）只在必要時做，且**只在最外層做一次**。

| 動作 | 鍵 | 由哪一層持有（檔案） |
|---|---|---|
| Ghostty 自己的 tab 切換 | `ctrl+shift+←/→` | Ghostty（`ghostty.conf` 的 `next_tab`／`previous_tab`，**明確寫出**不靠預設） |
| opencode session tab 切換 | `alt+↑`／`alt+↓`（內建）＋ `alt+←`／`alt+→`／`alt+j`／`alt+k` | opencode（`cli.json` 的 `session.tab.previous`／`next`；終端與 tmux 都直通，不需任何改寫） |
| opencode agent 循環 | `tab`／`shift+tab` | opencode（`cli.json` 的 `agent.cycle`；還原 V1 手感） |
| 開新 session | `ctrl+l` | opencode（`cli.json` 的 `session.new`） |
| 關閉 session tab／離開 | `ctrl+q`（關 tab）／`ctrl+c`（輸入框空時離開） | opencode（`cli.json` 的 `session.tab.close`／`app.exit`；關掉最後一個 tab 不會離開） |
| opencode 重置（開新 session ＋ 重載） | `ctrl+shift+l` | 見 #`Ctrl+Shift+L` → opencode reset-session |
| opencode 重置（送不出 shift 的終端） | `ctrl+alt+l` | tmux（`tmux.conf` 的 `M-C-l`：焦點是 opencode 時灌同一串 CSI-u，否則送 `ESC` ＋ `0x0c`）。沒有 kitty 協議的終端（Crostini／vshd）裡 `ctrl+shift+l` 與 `ctrl+l` 同為 `0x0c`，故留這顆可辨識的替代入口；binding 以 `list-keys` 驗證已註冊，端到端按鍵未實測 |
| opencode 服務重啟 | `ctrl+shift+\``（主力，需 Ghostty）／`ctrl+\`（備案，跨終端） | 前者：Ghostty 的 `text:\x1c` 改送 `0x1c` 位元組（Crostini 等無 Ghostty 的機器不可用）；後者：`0x1c` legacy → tmux 直通 → opencode（2026-10-27 本機與 Crostini 皆實測有效）。兩者都收在 `cli.json` 的 `service.restart`；`ctrl+space`／`ctrl+\`` 不可用 |

**三個關鍵取捨（否決的替代方案）**：

1. **為何把 `ctrl+tab` 交還 Ghostty、opencode 改用 `alt+方向鍵`**（2026-10-27，取代 2026-10-12 的交換）：
   舊案把 `ctrl+tab` 改寫成 `Alt+Down/Up` 送給 opencode，代價是**吃掉 Ghostty 自己的 `next_tab`**。
   現案反過來：終端不再改寫任何鍵，opencode 用它內建就有的 `alt+↑`／`alt+↓`，並在 `cli.json`
   追加 `alt+←`／`alt+→`。這四個鍵在 Ghostty 與 tmux **都沒有**預設綁定（已實測），
   所以「一個動作只由一層持有」仍然成立，而且少了一層轉譯。
   代價：`alt+←`／`alt+→` 原本是輸入框的「按詞移動」，改由 `ctrl+←`／`ctrl+→` 與 `alt+b`／`alt+f` 擔當。
2. **為何選方向鍵而非字母鍵**：`Ctrl+Shift+字母` 可能與 `Ctrl+字母` **同編碼**
   （例：`ctrl+shift+l` 長期無法確認可用），而 Ghostty 天生能區分「修飾鍵 ＋ 方向鍵」。
3. **為何 `service.restart` 由終端改送 `0x1c`**（2026-10-27 定案）：
   反引號的 ctrl 位元組是 `0x00`（與 `ctrl+space` 同值），tmux 的 VT10x pane 收不到 shift 資訊，
   所以 `ctrl+\`` 與 `ctrl+shift+\`` **都會**被命名為 `ctrl+space`；而 `ctrl+space` 在 Crostini
   又被 host 層的輸入法切換吃掉，且與 `ctrl+@`／`ctrl+2` 等所有 NUL 來源碰撞 ⇒ 此路不通。
   正解是：opencode 綁**實體 `ctrl+\`**（`0x1c`，legacy 直通），再讓終端把其他順手的 chord
   改送**同一個位元組** —— `ctrl+shift+backquote=text:\x1c`（Zig string literal）。
   這比「改寫成另一顆具名鍵」（曾試 `CSI 1;5H`＝Ctrl+Home）更穩：不必猜 app 端怎麼命名。
   位元組層細節與隔離測試法 → opencode-config 的 `playbooks/gotchas.md` 的 `## tmux` 分節。

**為何 Ghostty 設定檔納入本 repo**（2026-10-12）：
①該檔 3.7 KB、當日被改動多次，卻**完全不在任何 git repo**（真檔），備份只在 `/tmp`；
②本 repo 已是「終端 ＋ 編輯器設定」的家（`tmux.conf`、`kitty.conf` 皆 symlink）；
③檔名不是慣例的 `config` —— `strace` 實測 Ghostty 開啟的**就是** `config.ghostty`，
  故 symlink 必須沿用該檔名。

**驗證**：`ghostty +list-keybinds`（確認覆寫生效、symlink 被跟隨）。

**overlay 載入線的兩個實測性質**（1.3.1 於 2026-10-27 首測，1.4.0 於 2026-10-29 複驗）：`config-file = ~/…` **會展開 `~`**；
但**指向不存在的檔案時靜默略過**（`rc=0`、零輸出）——所以「沒報錯」不代表 overlay 載入了，
判準只有 `ghostty +list-keybinds` 出現該 overlay 的鍵。

## 腳本與 UI

### 多層 script 除錯：每層獨立輸出

一條按鍵可能穿過 `nvim keymap → Lua → io.popen → tmux CLI → target pane`，任一層的錯在其他層都看不見（使用者只看到「沒反應」）。**原則：逐層加獨立 debug，不要用當前層的錯誤去猜下一層。** 每層只回答三題：這層到了嗎？收到什麼？傳出什麼？

| 層 | 手法 |
|---|---|
| Lua | `vim.notify("[layer] pane=" .. tostring(paneId), vim.log.levels.WARN)` |
| tmux CLI | `_G.run_cmd`（`nvim.d/my/utilities.lua`）已 `2>&1`，把回傳字串 surface 出來，不要猜 |
| 落地 | append 到 `/tmp/debug.log` |

**不要一次加滿**：從第一層開始，確認通了再往下一層。

### pane 偵測用 marker，不用順序

> 範圍：**只限 nvim → tmux 的 `console_ctl` 層**（marker `leftpane`）。鍵位 toggle 用的是另一套（`bin/tmux-panes.sh` 的 `left-<type>` ＋ `pane_left` 幾何）→ opencode-config 的 `playbooks/gotchas.md` 的 `## tmux` 分節（「pane 繼承 tmux server 的環境；pane 分類不能用子字串」）。

**別用位置挑 pane**：`tmux list-panes | grep -v active | head -n1` 在 ≥3 個 pane 時會抓錯。正解是 marker：`console_ctl` 開 pane 時注入 `echo leftpane > /dev/null`，之後用 `#{pane_start_command}` 比對。

**兩條會咬人的規則**：

1. **不要剝掉 `%` 前綴**。`#{pane_id}` 是 `%37`，`%` 是 ID 的一部分；`gsub('%%','')` 會得到 `37` → `can't find pane: 37`。
2. **插值前先跳脫引號**。`run_cmd` 經 `io.popen` 進 `zsh -c '...'`，`cmd` 內未跳脫的 `"` 會破壞外層引號（`string.gsub(cmd, '"', '\\"')`）。

**三分支**：工具已在 → 關掉它；無 marker pane → `splitw -dh`；marker pane 是另一個工具 → `splitw -dv -t "<paneId>"` 再關掉舊的。

### `fzf-tmux-popup` 的引號地雷

**症狀**：popup 一閃即關。**根因**：`opts=$(printf "%q " "${args[@]}")` ＋ 之後**未加引號展開** `"$fzf" $opts` → `%q` 插入的 `\` 不會被移除 → CLI args 含 `#`（hex 色）或空白時，fzf 收到 `bg+:\#1a5f68` → `invalid color specification` → 秒退。（實測：`--color='bg+:\#1a5f68'` exit 2；`bg+:#1a5f68` exit 0。）

**修法**：`eval \"$fzf $opts\"` 讓 `%q` 的跳脫被重新解析。**首選路徑**：走 `FZF_DEFAULT_OPTS`（以 `export` 寫進 argsf，再由 bash 重新解析）→ 反斜線正確還原、空白也保得住。

**`FZF_DEFAULT_OPTS` 的切分規則**：fzf 用 shell 規則切分該字串 → **尾隨空白會被當參數分隔符吃掉**（`--prompt=❯  ` 變成 `>fms`）。要保留空白**必須在字串內加引號**：`--prompt='❯  '`。

**popup 內不展開 tmux format**：`display-popup` 的 shell-command（以及 `-e`／`-T`）**不展開** `#{pane_index}` 之類的 format；要帶 format 值需用 `run-shell`（它會先展開）或其他外部通道。

**本 repo 現值**（`bin/open-project`）：

```bash
export FZF_DEFAULT_OPTS="--border=rounded --border-label=Projects --info=inline-right --prompt='❯  ' --pointer=${FZF_PTR:-🢖} --marker=✓ --print-query --expect=alt-enter,ctrl-n,ctrl-y --header='Alt-Enter 開opencode │ Ctrl-n 新spark │ Ctrl-y 轉正' --color=fg:252,bg:#114b52,hl:114,fg+:255,bg+:${FZF_SELBG:-#1f1a1a},hl+:114,info:244,prompt:114,pointer:114,marker:114,spinner:114,header:244,border:#2b7d88,label:250"
```

tmux 端配合：`popup-border-lines none` + `popup-style bg=#114b52,fg=themewhite`；可覆寫通道 `FZF_PTR`（pointer）、`FZF_SELBG`（highlight 底）。

### 單 pane 全螢幕 toggle：工具一退出，視窗跟著消失

**遇到**：在只有一個 shell 的新視窗按 `Ctrl+o`（或 `Ctrl+n`），工具佔滿整個視窗；用完按 `Ctrl+c` 退出，**整個 tmux 視窗一起消失**，只能重開窗、cd、再開工具。

**原因**：`pane_lib::toggle_pane` 對「只有一個 pane 且是 main shell」的視窗走全螢幕分支 —— 直接 `respawn-pane` 把那個 shell 換成工具，不是分割。工具結束等於唯一 pane 結束，tmux 沒有其他 pane 可留 → 視窗關閉。這是「全螢幕」的必然代價，不是 bug。

**行動**：接受視窗可丟，改用可重建的入口 —— `bin/open-project --last --opencode`（綁 `Ctrl+Alt+o`）讀 `~/.open-project.mru` 重建視窗，`bin/opencode-spawn` 會帶 `-c` 接回該目錄上一個對話。想要「退出後視窗還在」就別從單一 shell 直接開全螢幕：`Ctrl+s` → `Enter` 開純 shell 後，先按 `Ctrl+n` 讓 nvim 接管（全螢幕），再按 `Ctrl+o` 才會分割成兩格（實測 40:60）；直接在單一 shell 上按 `Ctrl+o` 仍是全螢幕，退出時視窗照樣關閉。

### 專案快取只能在既有檔案上原地補，不可新建單筆

**遇到**：新增一個實驗專案後，`Ctrl+s` 清單只剩那一筆，其他專案全部不見，但沒有任何錯誤訊息。

**原因**：`list-projects` 以「快取檔存在」當作「已掃描完整」的判斷；快取被 `tmux.conf` 的 `rm -f` 清掉後，若建立專案的腳本自己寫了一行進去，下一個讀取者會把那一行當成完整清單，不會重掃。

**行動**：建立類腳本（`bin/spark`）只在 `~/.open-project.cache` **已存在**時原地補一行，否則什麼都不寫、留給下一次 `list-projects` 全量建置。驗證：`rm -f ~/.open-project.cache` → 建新專案 → 按 `Ctrl+s`，應看到完整清單而非單筆。

### pane pointer／icon 選字：三個判準

1. **UCD `EastAsianWidth.txt`**：`N`=1 格、`W`=2 格、`A`=模糊（依終端）。
2. **tmux 實測佔格**（游標欄法，**必須有對照組**）：`printf 'XX<glyph>'; tmux display -p '#{cursor_x}'` → 欄位 − 2 = 佔格數；用 `x`(1)、`世`(2) 驗證方法有效。
3. **誰在畫它**：`fc-list ":charset=<碼位>" family`。由主字型畫 → 最穩；只有 fallback（如 Noto Sans Symbols2）→ 依賴單一來源。

**結論：箭頭無法「變大」。** 掃過箭頭／三角區塊，**沒有任何箭頭是 `Emoji_Presentation=Yes`**（＝沒有天生 2 格的箭頭）；大小完全由「哪個字型畫它」決定。要更大只有兩條路：① 換**填滿格子**的字符（`█` `▐` `e0b0`，由主字型畫、無 fallback 風險）；② 挑多來源涵蓋的字符，再調 ghostty 字型鏈順序讓「畫得大的字型」排前面。

現值：`bin/open-project` 的 `--pointer=${FZF_PTR:-🢖}`；`🢖`/`🡆` 的 fallback 來源都只有 Noto Sans Symbols2。

**實測（皆 1 格）**：`➤` U+27A4、`⮞` U+2B9E、`⮚` U+2B9A、`🢖` U+1F896、`🡆` U+1F846、`➜` U+279C 皆 EAW=N；`▶` U+25B6、`▌` U+258C 為 A（模糊），但 tmux 實測仍判 1 格。

### Hererocks／LuaRocks：整條鏈不需要，直接拆掉

**症狀**：`:PackerSync` 每次都停在 `luarocks-hererocks` 任務（"cannot update"），nvim 本身正常。

**根因（2026-11-03 實測）**：`hererocks.py -j 2.1.1774638290` → `Error: bad LuaJIT version 2.1.1774638290`。Neovim 的 LuaJIT 版本字串是帶 timestamp 的 rolling 版本，hererocks 只認官方版本（`2.1.0-beta3` 等）；AppImage 每次升級都可能換字串 → packer 每次 sync 都重試建 env，必然失敗。

**修法（已採用）：刪掉 `use_rocks`，不要去修 hererocks。**

- `lua-cjson`：移除 rock 後，repo 內已無任何 `require "cjson"`（`telescope-external` 改走逐行輸出，不需要 JSON；剩下的是 `plugin.lua` 與 `telescope-external.lua` 註解裡的敘述性提及）；模組載入不受影響。
- `f-strings`：整個 repo 沒有任何 `require`，屬裝飾性。
- 移除 `packer.luarocks` 的 require 與兩行 `use_rocks` 之後，`plugin/packer_compiled.lua` 仍會留一段 `Luarocks path setup`（`packer/compile.lua` 無條件產生）—— 它只是 append 一條不存在的 `package.path`，無害，不要為了消掉它去改 plugin。

**若哪天真的要 rock**：`hererocks.py -j 2.1 -r latest <dir>`（只 pin major.minor）；並注意 `stdpath('cache')` 由 `XDG_CACHE_HOME` 決定，本機是 `~/.cache/AppImage-Cache`（不是 `~/.cache/nvim`）。

### `nvim-uid`：ueberzug 已死 → chafa；puppeteer 26 → Node ≥ 22.12

**功用**：FIFO 收 `url <...>` → puppeteer 截圖到 `~/.nvim-uid/web.png` → 畫進當前 pane。FIFO 路徑 `/tmp/nvim-uid-<COMPOSE_PROJECT_NAME>.sock`。

**四個升級障礙**（都是「換環境才炸」型）：

1. **`ueberzug` 在 Python 3.12 已死**（RuntimeError，專案停止維護）→ 改 `chafa`：ANSI 區塊、不需 tmux passthrough、且 `tmux capture-pane` 可客觀驗證輸出。
2. **puppeteer 26 要求 Node ≥ 22.12** → 用 nvm 安裝一條滿足門檻的線（本機現值 `node -v` = v24.22.1，LTS `Krypton`；另有 20.20.2／24.16.0）。nvm 的全局套件是 per-version：切換前先 `npm ls -g --depth=0` 確認沒有要重裝的。
3. **npm 11 的 install-scripts 審核會讓 puppeteer 的 postinstall 不跑**（2026-12-02 實測 npm 11.19.1）：`npm install` 回 0，但只留一行 `install-scripts … not yet covered by allowScripts` → Chrome 沒下載，`nvim-uid` 到 `launch()` 才說找不到瀏覽器。補救是 `npx puppeteer browsers install chrome`（或 `npm install-scripts approve puppeteer` 後重裝）。驗證不看 `npm install` 有沒有報錯，要看 `npx puppeteer browsers list` 有沒有對應版本。
4. **Ubuntu 24.04 AppArmor 限制 unprivileged userns** → Chrome 起不來（`zygote_host_impl_linux.cc: No usable sandbox`）→ launch 加 `args: ['--no-sandbox']`。**只指向自家 dev server**：無沙箱渲染任意網頁等於開後門。

**現值（2026-12-02）**：`puppeteer` 26.0.0 對應 Chrome 158.0.8127.91；`node bin/nvim-uid file:///tmp/…html` 回 0，產出 `~/.nvim-uid/web.png`（1536×1152，`file` 判為 PNG）。

**兩個實作陷阱**：

- **`tmux display -p` 會指到錯的 client**（detached／多 client 時回錯值或直接拋錯）→ 一律 `tmux display-message -p -t "$TMUX_PANE"`。
- **FIFO 訊息不能用 `split(/\s+/)` 取 URL** —— URL 可含空白（`data:` URL 就是），會被截斷成半條字串，症狀是「畫面全白」。用第一個空白切分即可。

**用法**：`nvim-uid <url>` 單次渲染並結束；`nvim-uid` 常駐聽 FIFO。

**同一個渲染器也服務 telescope 的圖片預覽**：`_G.media_files()`（`nvim.d/my/telescope.lua`）用 `chafa` 當 termopen previewer，因此 `telescope-media-files.nvim`（內含 ueberzug wrapper）已不需要。

### pane 的環境變數：非互動 shell 與 direnv 的三個坑

**症狀**：pane 內工具少了 `COMPOSE_PROJECT_NAME`／`COMPOSE_FILE`，`docker compose`／`reboot-dev` 打到別的 stack（或看起來正常、其實打到目錄名 default）。

**根因 1 — toggle 開的 pane 是非互動 shell**：tmux 執行 pane 命令走 `zsh -c`（實測 `$-` = `569X`，沒有 `i`），不讀 `.zshrc` ⇒ 沒有 nvm 的 PATH，也**沒有 direnv hook**。所以 env 必須由該 pane 的啟動命令自己載，不能指望「shell 已經載好」。

**根因 2 — `eval "$(direnv export bash)"` 空輸出仍回 0**：direnv 未 allow、或目錄沒有 `.envrc` 時輸出為空且 **exit 0** ⇒ `eval ""` 回 0 ⇒ 後面的 `|| . ./.envrc` **永遠不會跑**，症狀是「靜默無 env」。必須先驗輸出非空：

```bash
[ -f .envrc ] && { _e=$(direnv export bash 2>/dev/null); [ -n "$_e" ] && eval "$_e" || . ./.envrc 2>/dev/null; }
```

**根因 3 — 裸 `source` 只加不減**：`cd` 離開後上一個 repo 的 `COMPOSE_*` 仍在，這正是打錯 stack 的成因。interactive shell 交給 direnv hook（`~/.zshrc`），它會 `unset` 不屬於當前目錄的變數；非互動 pane 沒有這個好處，只能選「明確覆寫」的 `.envrc`。

**現值**：`bin/open-project` 預設開一個停在 repo 路徑的純 shell（交給互動 shell 的 direnv hook）；選單按 `Alt+Enter`（或加 `--opencode`）則開全螢幕 opencode（經 `bin/opencode-spawn` 載入 `~/.config/opencode/.env` 與 `.envrc`，有既有對話才加 `-c` 避開新目錄 `"dummy"` 400 紅字）。`bin/toggle-opencode` 與 `bin/open-project --opencode` 共用 `bin/opencode-spawn`；`bin/toggle-nvim` 在**目標 repo** 目錄裸 `source .envrc 2>/dev/null`（只對純 shell 的 `.envrc` 有效；本 repo 本身沒有 `.envrc`）。

**分割比例取決於「誰先佔滿視窗」**：nvim 全螢幕後切 60% → 40:60；opencode 全螢幕後切 **40%** → 40:60。要兩個順序一致，左側工具就必須是 40%（35% 會使後按的那序變成 35:65）。

**驗證**：拋棄式 server ＋ `TMUX=<socket>,0,0`，讓腳本打到探針而非現行 server：

```bash
tmux -L probe -f /dev/null new-session -d -x 200 -y 50
SOCK=$(tmux -L probe display -p '#{socket_path}')
TMUX="$SOCK,0,0" bin/open-project nvim-config      # 開純 shell 窗、停在 repo 路徑
TMUX="$SOCK,0,0" bin/toggle-nvim "@1"              # 單一 main pane → 全螢幕接管
TMUX="$SOCK,0,0" bash -c 'source bin/tmux-panes.sh; pane_lib::toggle_pane opencode "sleep 60" 60% /tmp @1'
tmux -L probe list-panes -t @1 -F '#{pane_left}|#{pane_width}'   # 期望 0|79 / 80|120
```

### 主機相依的兩件事：外部工具、家目錄路徑（都會靜默失敗）

**① 呼叫外部工具前先 `executable()` 檢查**：`io.popen("xclip …", "w")` 在工具不存在時**不會回錯**，write 進去的東西直接消失 —— 症狀是「按了貼上沒反應」。

```lua
-- 實測（本機）：executable("xclip") == 0、xsel 存在 → 舊寫法靜默失效，改用偵測後挑一個
for _, cmd in ipairs({ "wl-copy", "xclip -selection clipboard", "xsel --clipboard --input", "pbcopy" }) do
  if vim.fn.executable(cmd:match("^(%S+)")) == 1 then … return true end
end
```

全都沒有時退回 `vim.fn.setreg("+", text)` 並 `vim.notify` 提示一次（用 flag 去重，避免每次操作都吵）。現值在 `nvim.d/my/send.lua` 的 `M.copy_to_clipboard`。

**② swap／undo 目錄不要寫死 `$HOME`**：`o.directory`／`o.undodir` 寫成 `/home/<user>/…` 時，在 `$HOME` 不同的機器上**兩者都靜默失效**（swap 落空、persistent undo 完全沒作用，且沒有錯誤訊息）。改用 nvim 自己的 state 目錄，並先建立：

```lua
local state_tmp = vim.fn.stdpath("state") .. "/tmp"
vim.fn.mkdir(state_tmp, "p")
o.directory = state_tmp
o.undodir = state_tmp
```

**通用判準**：設定檔裡只要出現「絕對家目錄路徑」就是換機定時炸彈 —— 用 `$HOME`／`stdpath`／symlink 反推（後者見 #設定重載與 binding 的兩個硬要求 的 `@nvc_bin`）。`bin/config-audit` 的第 1 項會掃出來（**連本機使用者的路徑也算違規**，因為換 device 一樣壞）。


### 專案選單已有 tmux `Ctrl+S`，不要在 nvim 內重做

- **遇到**：想在 nvim 內做「列出所有 repo、選一個開」的 picker（例如把 `telescope-external` 接上 `bin/list-projects`）。
- **事實**：`tmux.conf` 有 `bind-key -n C-s run "open-project"` —— fzf 彈窗，選中後**新開 tmux window 並切到該 repo**；它的資料來自 `bin/list-projects` 的 cache。
- **行動**：要開專案就用 `Ctrl+S`。真的要在 nvim 內接清單，就接「沒有其他入口」的來源；不要把 `list-projects` 再接一次 —— 在 nvim 裡選中只會 `:e <目錄>`（看目錄，不會 cd、不開 window），語意比 `open-project` 弱。


### `install.sh` 的兩個「看起來成功」（目錄守衛與 tmux 重載）

**症狀**：新機跑完 `install.sh` 印出 `Symlinks done`，但 `~/.config/ghostty/config.ghostty` 不存在；或結尾印 `Reload tmux done`，設定其實沒載入。

**根因**：

1. 舊寫法 `[ -d ~/.config/ghostty ] && ln -s …` —— ghostty（與 kitty）的設定目錄是**應用首次啟動才建立**，新機沒有目錄 → `&&` 直接短路、跳過連結，而腳本沒有 `set -e`，所以整段仍以成功結束。
2. 舊寫法在結尾直接 `tmux source-file ~/.tmux.conf` —— `source-file` 需要已啟動的 server；沒有 server 時回 exit 1（`error connecting to … (No such file or directory)`），但下一行照印 `Reload tmux done`。

**行動**：目錄不存在時先 `mkdir -p` 再連結並印一行說明；tmux 載入包進 `tmux info >/dev/null 2>&1` 的條件，沒有 server 時改印「啟動後再跑」的提示。**不要把「存在才做」的守衛加回來** —— 它會把「沒做」偽裝成「成功」，而且沒有任何錯誤訊息。

**驗法**：以臨時 `HOME`（`~/.config/ghostty` 不存在）跑一次，確認目錄被建立且 `readlink -f` 指回 repo 的 `ghostty.conf`；把 `TMUX_TMPDIR` 指向「存在但沒有 server」的目錄跑第二次，確認印出提示而非 `Reload tmux done`。回歸防護：`bin/config-audit` 的第 5、6 項會擋住這兩種寫法回來。

### `install.sh` 的 pynvim 門檻驗錯了對象（python 升版後整台安裝被擋）

**症狀**：`:checkhealth provider` 報 `Command error … pynvim-python`（套件留在舊 Python 的 site-packages，console script 的 shebang 卻指向新 Python）；若有人把 pynvim 當硬門檻，`./install.sh` 會在這種機器上直接中止。

**根因（三層，缺一不可）**：

1. `pip3 list` 問的是 `pip3` 背後的解譯器 —— 本機是系統 Python **3.14**，而 pynvim 在 `~/.local/lib/python3.12/site-packages`（升版前的使用者站點），兩邊不是同一個 Python。
2. `~/.local/bin/pynvim-python` 是 pip 產生的 console script，shebang 寫死 `/usr/bin/python3`；python 升到 3.14 後它 import pynvim 必定失敗，而 nvim 探測 provider 時會先試這支。
3. 本 repo 的設定**沒有使用 python provider**：`grep -rn 'python3_host_prog\|pynvim' vimrc.lua nvim.d` 零命中（唯一命中是 LSP 的 `documentFormattingProvider` 能力旗標，與 Python 無關）。把它當致命門檻本身就不合理。

**行動**：檢查改成 `python3 -c 'import pynvim'`（問 nvim 真正會用的解譯器）並降為提示，不再中止安裝；失效的 console script 移出 `~/.local/bin`。要真的用 python plugin 時，另建 venv 並用 `g:python3_host_prog` 指過去 —— 那是主機專屬設定，住 `~/.config/nvim/local.lua` overlay，不進 repo。

**現值（2026-12-02）**：系統 Python 3.14 受 PEP 668 保護（`pip install --user pynvim` 被拒），因此在 `~/.local/share/nvim/py3env` 建 venv 安裝 pynvim，`~/.config/nvim/local.lua` 設 `vim.g.python3_host_prog` 指到該 venv；`:checkhealth provider` 顯示 pynvim 0.6.0、零 ERROR。

**判準**：沒有 pynvim 的機器上 `./install.sh` 仍能完成；`checkhealth provider` 只剩「未安裝」的 warning，不是 ERROR。

## Ghostty 版本升級：noble 的 GTK 門檻與 AppImage 路線

**觸發**：想升級 Ghostty、`apt` 說已是最新、或終端打完升級指令後「服務 failed、所有視窗消失」。

**① 1.4+ 在 noble 上不可能用 apt**（2026-10-29 量測）：Ghostty 1.4 把 GTK 下限拉到 **4.18 / libadwaita 1.7**，
本機 noble 是 **4.14.5 / 1.5.0**；`ghostty.org/docs/linux` 明文寫「Ubuntu 24.04 LTS 不符」。
mkasberg PPA 對 noble 停在 `1.3.1~ppa2`，snap stable 也是 1.3.1 → 等再久都不會有。
（附帶事實：Ubuntu 26.04 官方 repo 的 ghostty 是 **1.3.0**，換 OS 不會換到 1.4。）
→ 解法是**自帶 GTK 的 AppImage**（實測 runtime GTK 4.24.1 / Adwaita 1.10.0），由 `bin/ghostty-appimage` 管理。

**② AppImage 與 `Type=notify-reload` 相衝（會讓整個終端消失）**：AppImage runtime 會 fork，
`sd_notify(READY=1)` 來自**子行程**，systemd 以 `NotifyAccess=main` 拒收：

```
Got notification message from PID 344033, but reception only permitted for main PID 344029
```

症狀是啟動卡 90 秒後 `Result: timeout`、`Failed to start`，而畫面上的視窗同時被帶走。
處置：在 drop-in 目錄（本機 `/usr/local/share/systemd/user/app-com.mitchellh.ghostty.service.d/`）放 `[Service]` `NotifyAccess=all`（腳本已自動安裝；`systemctl --user cat` 可見）。

**③ terminfo 必須存在，而且不能放 `/usr/local`**：Ghostty 對子行程設 `TERM=xterm-ghostty`，
但 `infocmp -D` 顯示 ncurses 只搜 `/usr/share/terminfo`、`/etc/terminfo`（外加 `~/.terminfo`）。
移除 deb 後 `/usr/share` 那份會消失 → 放 `/etc/terminfo/x/xterm-ghostty`。
（兩者內容實測**功能相同**，diff 只差註解路徑；拷貝是為了「檔案存在」，不是為了新能力。）

**④ 優先序是自動的，不要改任何打包檔**：AppImage 內附的 desktop entry／dbus service／systemd unit
全部用**裸 `ghostty`**（靠 PATH 解析），裝到 `/usr/local` 後 `/usr/local/bin`、`/usr/local/share`、
`/usr/local/share/systemd/user` 都排在 `/usr` 前面（`systemctl --user cat` 可驗）。

**⑤ tmux server 會殘留舊版環境變數**：舊版 Ghostty 設給子行程的 `GHOSTTY_RESOURCES_DIR`／`GHOSTTY_BIN_DIR`
留在 tmux 全域環境裡 → 新版啟動時會讀到**舊路徑**（日誌：`found Ghostty resources dir: /usr/share/ghostty`），
deb 移除後更是指向不存在的目錄。換版後清掉：

```bash
tmux setenv -gu GHOSTTY_RESOURCES_DIR; tmux setenv -gu GHOSTTY_BIN_DIR   # 一次一個，串在同一行會被當成 name=value
```

**⑥ 驗證三步**（缺一就會「看起來升級了」其實沒有）：
`ghostty +version`、`systemctl --user show app-com.mitchellh.ghostty.service -p MainPID` 對
`pgrep -af ghostty.AppImage`、`TERM=xterm-ghostty infocmp >/dev/null`。

**⑦ 觀察到但未定位**：下載後**首次**直接執行 AppImage 曾卡住兩次（>60s、>120s，`+version` 與
`+validate-config` 各一次）；之後連續多次皆 ~40ms 正常。腳本因此一律用 `timeout` 包住外部呼叫。

**⑧ 圖示會被 `rsync --chmod=0644` 靜默弄壞**（2026-10-29 實際事故）：`--chmod` 沒分檔案／目錄時，
目錄的 x 位會被拔掉 → `hicolor/` 變成 `drw-r--r--`，無法被 traverse，icon theme 查不到 →
dock 顯示通用圖示，**沒有任何錯誤訊息**（`ls` 還看得到 png，`find` 也數得到 10 個）。
判準：`find /usr/local/share/icons -type d ! -perm -u+x` 必須無輸出。正解是
`rsync -rlptD --chown=root:root --chmod=D0755,F0644`。

**⑨ 不要直接覆寫正在執行的 AppImage**：`install <src> <dest>` 會就地改寫同一個 inode，
執行中的行程可能讀到半套內容。改成寫 `.new` 再 `mv`（rename 換目錄項，舊行程保留舊 inode）。

**⑩ 兩個 AppImage 環境副作用（只記錄，不處理）**：`AppRun.lib` 會把 `XDG_CACHE_HOME` 改寫成
`~/.cache/AppImage-Cache`（因此各工具 cache 都在那裡，屬正常）；`AppRun.sh` 會把 `$APPDIR/bin`
前置到 `PATH`（故終端內 `command -v ghostty` 指到 `/tmp/.mount_ghost*/bin/`，腳本內驗證請用絕對路徑）。

## tldr／tealdeer：apt 版抓不到頁庫

**症狀**：`tldr --update` → `Could not decompress downloaded ZIP archive: invalid Zip archive: Could not find central directory end`。

**根因**：noble 的 `tealdeer 1.6.1` 硬編碼 `https://tldr.sh/assets/tldr.zip`；該網址現在回 **HTML**（靜態資產搬家），
而 GitHub release 的 `tldr.zip` 仍正常。這是 client 端的死連結，不是網路問題。

**解法**：用 release 的 static musl binary（v1.9.1，`.sha256` 對帳後 `install` 到 `/usr/local/bin/tldr`），
再 `tldr --update`（實測 1.9s、7394 頁）。apt 套件移除，維持單一 owner。

**判準**：`tldr --show-paths` 的 cache 位置取決於 `XDG_CACHE_HOME`；在 Ghostty 開的 shell 內會是
`~/.cache/AppImage-Cache/tealdeer`（見 #Ghostty 版本升級：noble 的 GTK 門檻與 AppImage 路線 的 ⑩），屬正常。若該目錄被刪，`tldr` 會要求重跑 `--update`。

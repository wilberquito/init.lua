local function map(mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { desc = desc })
end

-- Moving content around without losing the selection
map("v", ">", ">gv", "Indent and keep selection")
map("v", "<", "<gv", "Outdent and keep selection")
map("x", "J", ":m '>+1<CR>gv=gv", "Move selection down")
map("x", "K", ":m '<-2<CR>gv=gv", "Move selection up")

-- Window navigation
map("n", "<C-h>", "<C-w>h", "Window left")
map("n", "<C-j>", "<C-w>j", "Window down")
map("n", "<C-k>", "<C-w>k", "Window up")
map("n", "<C-l>", "<C-w>l", "Window right")

-- Clear search highlight
map("n", "<Esc>", "<cmd>nohlsearch<CR>", "Clear search highlight")

-- Every jump lands at the TOP of the screen (`zt`), so what you jumped to is
-- read top-down, with the rest of it below. `scrolloff` (12) keeps that many
-- lines of context above the cursor, so it never sticks to the very first row.
-- `zv` opens folds the match might be hiding in.
--
-- `G` is left alone on purpose: `Gzt` would put the last line at the top and
-- leave the screen empty below it.
map("n", "n", "nztzv", "Next match")
map("n", "N", "Nztzv", "Previous match")
map("n", "<C-d>", "<C-d>zt", "Half page down (top)")
map("n", "<C-u>", "<C-u>zt", "Half page up (top)")
map("n", "*", "*ztzv", "Next word under cursor")
map("n", "#", "#ztzv", "Previous word under cursor")
map("n", "{", "{zt", "Previous paragraph (top)")
map("n", "}", "}zt", "Next paragraph (top)")
-- Jumplist. In a terminal <C-i> and <Tab> are the same byte, so this also
-- remaps <Tab> in normal mode -- to exactly what it already did, plus `zt`.
map("n", "<C-o>", "<C-o>zt", "Jump back (top)")
map("n", "<C-i>", "<C-i>zt", "Jump forward (top)")

-- Alternate buffer: the file you were in just before. A leaf on purpose, so it
-- never waits `timeoutlen` for a second key.
map("n", "<leader><leader>", "<C-^>", "Alternate buffer")

-- Close
map("n", "<leader>q", "<cmd>quit<CR>", "Quit window")
map("n", "<leader>x", "<cmd>bdelete<CR>", "Close buffer")

-- Window mode: <leader>w, then keep pressing -- like tmux `bind -r`.
--
--   h/j/k/l (or arrows)  push the border that way: 5 columns / 2 lines, the
--                        same steps as tmux prefix + arrow
--   H/J/K/L              swap with the window that way; the cursor goes with
--                        the buffer (tmux prefix + H/J/K/L does the same)
--   =                    make every window the same size
--   <Esc>                leave; any other key leaves AND runs as usual
--
-- The keys inside the mode are read with getcharstr(), not mapped, so
-- <leader>w stays a leaf and never waits `timeoutlen` (same trap as <leader>n).

-- Moves a border like tmux `resize-pane -L/-R/-U/-D`, not "grow/shrink": with
-- a window to the right, `l` widens this one; in the rightmost window the only
-- border is the left one, so `l` pushes it right and this window narrows.
local function resize(dir)
  local horizontal = dir == "h" or dir == "l"
  local fwd, back = horizontal and "l" or "j", horizontal and "h" or "k"
  local cur = vim.fn.winnr()
  local has_next = vim.fn.winnr(fwd) ~= cur
  -- Alone on this axis: there is no border to push, and `:resize` on a
  -- full-height window would grow the command line instead.
  if not has_next and vim.fn.winnr(back) == cur then
    return
  end
  local grow = (dir == fwd) == has_next
  local step = horizontal and 5 or 2
  vim.cmd((horizontal and "vertical " or "") .. "resize " .. (grow and "+" or "-") .. step)
end

-- Swaps BUFFERS, not windows: both windows keep their size and place, only the
-- content moves. Special buffers (nvim-tree, help, terminal, quickfix) have a
-- `buftype` and are never swapped.
local function swap(dir)
  local cur = vim.api.nvim_get_current_win()
  local other = vim.fn.win_getid(vim.fn.winnr(dir))
  if other == cur then
    return
  end
  local cur_buf = vim.api.nvim_win_get_buf(cur)
  local other_buf = vim.api.nvim_win_get_buf(other)
  if vim.bo[cur_buf].buftype ~= "" or vim.bo[other_buf].buftype ~= "" then
    return
  end
  local cur_view = vim.fn.winsaveview()
  local other_view = vim.api.nvim_win_call(other, vim.fn.winsaveview)
  vim.api.nvim_win_set_buf(cur, other_buf)
  vim.api.nvim_win_set_buf(other, cur_buf)
  vim.api.nvim_win_call(cur, function()
    vim.fn.winrestview(other_view)
  end)
  vim.api.nvim_set_current_win(other)
  vim.fn.winrestview(cur_view)
end

local window_mode_actions = {
  ["="] = function()
    vim.cmd.wincmd("=")
  end,
}
for _, dir in ipairs({ "h", "j", "k", "l" }) do
  window_mode_actions[dir] = function()
    resize(dir)
  end
  window_mode_actions[dir:upper()] = function()
    swap(dir)
  end
end
for key, dir in pairs({ ["<Left>"] = "h", ["<Down>"] = "j", ["<Up>"] = "k", ["<Right>"] = "l" }) do
  window_mode_actions[vim.api.nvim_replace_termcodes(key, true, false, true)] = window_mode_actions[dir]
end

local function window_mode()
  -- A hint in the corner, so the mode is visible. Not focused, not entered.
  local hint = " hjkl resize · HJKL swap · = equal · Esc done "
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { hint })
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    anchor = "SE",
    row = vim.o.lines - vim.o.cmdheight - 2,
    col = vim.o.columns,
    width = vim.fn.strdisplaywidth(hint),
    height = 1,
    style = "minimal",
    border = "rounded",
    focusable = false,
    zindex = 250,
    noautocmd = true,
  })

  local leftover
  while true do
    vim.cmd.redraw()
    -- pcall: <C-c> raises "Keyboard interrupt" out of getcharstr().
    local ok, key = pcall(vim.fn.getcharstr)
    local action = ok and window_mode_actions[key]
    if not action then
      leftover = ok and key or nil
      break
    end
    local done, err = pcall(action)
    if not done then
      vim.notify(err, vim.log.levels.ERROR)
      break
    end
  end

  pcall(vim.api.nvim_win_close, win, true)
  -- Like tmux ending a repeat: the key that is not part of the mode still
  -- does its normal job. <Esc> only leaves. "i" puts it BEFORE whatever is
  -- still waiting in typeahead (fast typing, pastes), so the order survives.
  if leftover and leftover ~= vim.api.nvim_replace_termcodes("<Esc>", true, false, true) then
    vim.api.nvim_feedkeys(leftover, "im", false)
  end
end

map("n", "<leader>w", window_mode, "Window mode (hjkl resize, HJKL swap)")

-- Command-line window -> telescope pickers
--
-- `q:`, `q/` and `q?` open the command-line window (cmdline.txt, c_CTRL-F). That
-- window is NOT a float and cannot be made one: "The window is always full
-- width and is positioned just above the command-line" (cmdline.txt:1202). So
-- instead of a bottom split, the history goes to a centred, fuzzy picker.
--
-- <CR> in the picker loads the entry into the cmdline (noice's centred popup)
-- so you can still edit it before running it. `:q` is untouched.
--
-- Those mappings are timed: type `q`, wait more than `timeoutlen` (400ms) and
-- then the second key, and nvim has already given up on the mapping -- the
-- builtin wins. `timeout = false` would fix the timing but it breaks the `q`
-- that STOPS a macro recording: it stays pending as the prefix of `q:`, so the
-- next `:` opens the picker instead of the command line. So the fallback is
-- intercepted instead of fighting the clock:
--
--   slow `q:`     -> builtin command-line window      -> CmdwinEnter
--   slow `q/ q?`  -> a plain `/` search (the `q` is dropped) -> CmdlineEnter
--
-- `vim.on_key` only remembers "the last normal-mode key was a lonely q", so a
-- regular `/` search keeps working untouched.
local q_pending = false

vim.on_key(function(key)
  local mode = vim.fn.mode(1)
  if mode == "n" and key == "q" then
    q_pending = true
    vim.g.q_redirect = nil
    return
  end
  if q_pending and (key == ":" or key == "/" or key == "?") then
    vim.g.q_redirect = key
  else
    -- A stale flag would hijack the NEXT plain `/` after a fast `q/` mapping.
    vim.g.q_redirect = nil
  end
  q_pending = false
end)

vim.api.nvim_create_autocmd("CmdwinEnter", {
  callback = function()
    local kind = vim.fn.getcmdwintype()
    -- Leave the cmdwin before it is ever painted: the redirect happens here,
    -- not after a redraw, so there is no bottom split to see.
    vim.cmd("quit")
    vim.schedule(function()
      if kind == ":" then
        require("telescope.builtin").command_history()
      else
        require("telescope.builtin").search_history()
      end
    end)
  end,
})

vim.api.nvim_create_autocmd("CmdlineEnter", {
  callback = function()
    local kind = vim.g.q_redirect
    vim.g.q_redirect = nil
    if (kind == "/" or kind == "?") and vim.fn.getcmdline() == "" then
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
      vim.schedule(function()
        require("telescope.builtin").search_history()
      end)
    end
  end,
})

-- `:marks` (bare) -> telescope marks picker
--
-- Hooked on <CR> instead of a `cnoreabbrev`: an abbreviation also fires on the
-- space, so `:marks a` would turn into `:Telescope marks a`. Here only an exact
-- `:marks` is redirected; `:marks abc` still runs the builtin with its filter.
vim.keymap.set("c", "<CR>", function()
  if vim.fn.getcmdtype() == ":" and vim.fn.getcmdline():match("^%s*marks%s*$") then
    return "<C-u>Telescope marks<CR>"
  end
  return "<CR>"
end, { expr = true, desc = "Bare :marks opens Telescope marks" })

-- Repeat the last f/t motion
map("n", "g;", ";;", "Repeat last find")

-- Diagnostics
map("n", "]d", function()
  vim.diagnostic.jump({ count = 1, float = true })
end, "Next diagnostic")
map("n", "[d", function()
  vim.diagnostic.jump({ count = -1, float = true })
end, "Previous diagnostic")

-- One switch for the whole diagnostic layer: signs, underline and floats.
-- `enable(false)` does not delete the diagnostics, it only stops the handlers
-- from drawing them, so `]d`/`[d` still navigate while hidden.
map("n", "<leader>lt", function()
  vim.diagnostic.enable(not vim.diagnostic.is_enabled())
end, "Toggle diagnostics")

-- Clipboard: explicit mappings on purpose. Setting `clipboard=unnamedplus`
-- sends every yank to the OS, which over SSH (OSC 52) pays latency on each one.
map({ "n", "v" }, "<leader>y", '"+y', "Yank to OS clipboard")

local function paste_clipboard()
  local lines = vim.fn.getreg("+", 1, true)
  if #lines == 0 then
    return
  end

  -- Respect the clipboard's real shape. `"+p` pastes char-wise in the middle of
  -- the line when the text has no trailing newline (browsers, chat, git log),
  -- which mangles the buffer. This mirrors the register type instead.
  local regtype = vim.fn.getregtype("+")
  local kind = regtype:sub(1, 1) == "V" and "l"
    or (regtype:sub(1, 1) == "\22" and "b")
    or "c"

  -- nvim_put does not touch the unnamed register, so the last yank survives.
  vim.api.nvim_put(lines, kind, true, true)
end

map("n", "<leader>p", paste_clipboard, "Paste OS clipboard")
map("x", "<leader>p", '"+P', "Replace selection with OS clipboard")

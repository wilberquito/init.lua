-- LaTeX: continuous compilation (latexmk -pvc) and a PDF viewer that reloads on
-- every build and follows the cursor (SyncTeX). The TeX distribution and the
-- viewers are programs: dotfiles/install/latex.sh provides them.
--
-- vimtex must load eagerly: it sets itself up on the `tex` filetype, and
-- lazy-loading it breaks inverse search coming back from the viewer.

-- Skim only exists on macOS; zathura does the same job on Linux. The full
-- `zathura` method finds the viewer window through xdotool, which only works on
-- X11, so Wayland (GNOME's default) uses `zathura_simple` instead.
local function pdf_viewer()
  if vim.fn.has("mac") == 1 then
    return "skim"
  end
  if vim.env.WAYLAND_DISPLAY == nil and vim.fn.executable("xdotool") == 1 then
    return "zathura"
  end
  return "zathura_simple"
end

-- Skim's own forward-search tool. `:VimtexView` would also work, but on Skim it
-- reloads the whole PDF on every call, which flickers when done on each cursor
-- rest; displayline only jumps, and runs in the background.
local skim_displayline = "/Applications/Skim.app/Contents/SharedSupport/displayline"

-- Moves the viewer to the cursor line (forward search), if the PDF exists yet.
local function sync_viewer()
  local pdf = vim.fn.eval("exists('*b:vimtex.compiler.get_file') ? b:vimtex.compiler.get_file('pdf') : ''")
  if pdf == "" or vim.fn.filereadable(pdf) == 0 then
    return
  end

  if vim.fn.has("mac") == 1 then
    if vim.fn.executable(skim_displayline) == 1 then
      -- -g: leave Skim in the background, focus stays in nvim
      vim.system({ skim_displayline, "-g", tostring(vim.fn.line(".")), pdf, vim.fn.expand("%:p") })
    end
  else
    vim.cmd("silent VimtexView")
  end
end

return {
  {
    "lervag/vimtex",
    lazy = false,
    init = function()
      vim.g.vimtex_view_method = pdf_viewer()

      -- Skim: jump to the cursor after every build, but leave focus in nvim.
      vim.g.vimtex_view_skim_sync = 1
      vim.g.vimtex_view_skim_activate = 0

      -- A paper always carries overfull-box warnings: only errors open the
      -- quickfix window (it opens without stealing the cursor).
      vim.g.vimtex_quickfix_open_on_warning = 0

      -- Mappings: <localleader> is <Space> like <leader>, so vimtex lives under
      -- <leader>l next to the diagnostics maps. It never overrides an existing
      -- map, so the global `<leader>lt` (toggle diagnostics) wins over its
      -- table of contents, which stays on `<localleader>lT`.
    end,
    config = function()
      -- Start latexmk -pvc as soon as a document opens, so saving is all it
      -- takes to refresh the PDF; `<localleader>ll` still toggles it by hand.
      -- The bang matters: plain `:VimtexCompile` is a toggle, and opening a
      -- second file of the same project would stop the running compiler.
      vim.api.nvim_create_autocmd("User", {
        pattern = "VimtexEventInitPost",
        group = vim.api.nvim_create_augroup("vimtex_autocompile", { clear = true }),
        command = "VimtexCompile!",
      })

      -- The PDF follows the cursor: once it rests on a new line for
      -- 'updatetime' (250ms), the viewer jumps there, also when switching
      -- between the project's files. Resting is what keeps j/k scrolling from
      -- flooding the viewer. `<localleader>lf` pauses it, to read another part
      -- of the PDF while editing. The last position is global, not per buffer,
      -- so coming back to a file always moves the PDF back to it.
      local follow = true
      local last_synced = nil
      local group = vim.api.nvim_create_augroup("vimtex_follow_cursor", { clear = true })

      vim.api.nvim_create_autocmd("CursorHold", {
        group = group,
        pattern = "*.tex",
        callback = function()
          if not follow or vim.fn.exists("b:vimtex") == 0 then
            return
          end
          local here = vim.fn.expand("%:p") .. ":" .. vim.fn.line(".")
          if here == last_synced then
            return
          end
          last_synced = here
          sync_viewer()
        end,
      })

      vim.api.nvim_create_autocmd("FileType", {
        group = group,
        pattern = "tex",
        callback = function(args)
          vim.keymap.set("n", "<localleader>lf", function()
            follow = not follow
            last_synced = nil
            if follow then
              sync_viewer()
            end
            vim.notify("PDF follows the cursor: " .. (follow and "on" or "off"))
          end, { buffer = args.buf, desc = "Toggle PDF following the cursor" })
        end,
      })
    end,
  },
}

local api = vim.api
local fn = vim.fn
local opt = vim.opt
local uv = vim.uv

-- Set early on; some plugins use <leader>.
vim.g.mapleader = ";"
vim.g.maplocalleader = ";"

-- Appearance
vim.g.indent_guides_tab_guides = 0
vim.g.indent_guides_guide_size = 1
vim.g.indent_guides_start_level = 2
vim.g.indent_guides_enable_on_vim_startup = 1
vim.g.indent_guides_exclude_buftype = 1
vim.g.indent_guides_exclude_filetypes = { "help", "fzf", "fzflua_backdrop" }

-- Display
vim.g.jellybeans_use_gui_italics = 0

local function gh(repo, rev)
  return {
    src = "https://github.com/" .. repo,
    version = rev,
  }
end

-- Plugins
vim.pack.add({
  -- Appearance
  gh("nanotech/jellybeans.vim", "ef83bf4dc8b3eacffc97bf5c96ab2581b415c9fa"),
  gh("vim-airline/vim-airline", "e40a696db0cb8ae412bceee93c94ff27091151ee"),
  gh("vim-airline/vim-airline-themes", "0e976956eb674db8a6f72fae4dda6d1277433660"),
  gh("nathanaelkane/vim-indent-guides", "a1e1390c0136e63e813d051de2003bf0ee18ae30"),

  -- Navigation
  gh("ibhagwan/fzf-lua", "33fe4b6f0c817c4d99a7baeea82c4d17e57efd64"),
  gh("folke/flash.nvim", "3be9bf7e85550045ec576379a0c45aac144d0438"),

  -- VCS
  -- Fugitive and gitsigns are the largest execution-surface plugins we keep,
  -- but both are mainstream, mature, and central to the workflow.
  gh("lewis6991/gitsigns.nvim", "a462f416e2ce4744531c6256252dee99a7d34a83"),
  gh("tpope/vim-fugitive", "61b51c09b7c9ce04e821f6cf76ea4f6f903e3cf4"),

  -- Code
  -- endwise/repeat are small workflow helpers that still buy real behavior.
  gh("tpope/vim-endwise", "eab530110d7a0d985902a3964894816b50dbf31a"),
  gh("tpope/vim-repeat", "65846025c15494983dafe5e3b46c8f88ab2e9635"),

  -- Misc
  -- eunuch and obsession stay because they match explicit filesystem/session
  -- workflows, with sessions now stored outside the repo.
  gh("tpope/vim-eunuch", "e86bb794a1c10a2edac130feb0ea590a00d03f1e"),
  gh("tpope/vim-obsession", "ed9dfc7c2cc917ace8b24f4f9f80a91e05614b63"),
}, {
  load = true,
  confirm = false,
})

-- Automatic Formatting
-- - c Auto-wrap comments using textwidth, inserting the current comment
--   leader automatically.
-- - q Allow formatting of comments with "gq".
-- - n When formatting text, recognize numbered lists.
-- - j Where it makes sense, remove a comment leader when joining lines.
opt.formatoptions = "cqnj"
opt.textwidth = 72                          -- Auto wrap width
opt.expandtab = true                        -- Insert spaces instead of tabs
opt.tabstop = 4                             -- Width of a tab character
opt.shiftwidth = 0                          -- Width of indent step (= tabstop)
opt.softtabstop = -1                        -- Num spaces inserted (= shiftwidth)
opt.shiftround = true                       -- Round to next indentation level

-- Display
opt.number = true
opt.colorcolumn = { "+0", "80" }            -- Show print margins
opt.list = true                             -- Show whitespace
opt.listchars = { tab = "> ", nbsp = "~" }  -- Replacement strings for whitespace
opt.termguicolors = true                    -- Use 24-bit color when available

-- User Interface
opt.mouse = "a"
opt.showtabline = 1                         -- Show tabs when more than one exists
opt.cursorline = true                       -- Highlight the current cursor line
opt.scrolloff = 5                           -- Keep lines above/below cursor
opt.sidescrolloff = 5                       -- Keep columns left/right of cursor
opt.virtualedit = "all"                     -- Allow cursor to be placed anywhere
opt.clipboard = "unnamedplus"               -- Use the traditional clipboard
opt.spell = true                            -- Enable spell checking by default
opt.wildignore:append({ "*.o", "*.d" })     -- Files to ignore with wildcards

-- Ignore color scheme if not installed.
pcall(vim.cmd.colorscheme, "jellybeans")


-- Navigation
require("fzf-lua").setup({
  defaults = {
    -- Keep the dependency surface lean; do not pull icon plugins in
    -- implicitly.
    file_icons = false,
    git_icons = false,
  },
})


require("flash").setup({
  modes = {
    char = {
      jump_labels = false,
    },
  },
})


-- Try gitsigns with defaults first.
require("gitsigns").setup()

-- CtrlP replacement:
-- prefer tracked/untracked Git files from the repo root, and fall back to a
-- plain file picker outside a Git worktree.
local function git_root(path)
  local result = vim.system({ "git", "-C", path, "rev-parse", "--show-toplevel" }, { text = true }):wait()
  if result.code ~= 0 then
    return nil
  end

  return vim.trim(result.stdout or "")
end

local function ctrlp_files()
  local fzf = require("fzf-lua")
  local cwd = uv.cwd()
  local root = git_root(cwd)

  if root then
    fzf.git_files({
      cwd = root,
      cmd = "git ls-files -co --exclude-standard",
    })
    return
  end

  fzf.files({ cwd = cwd })
end


-- Native replacement for vim-trailing-whitespace.
local function set_trailing_whitespace_highlight()
  api.nvim_set_hl(0, "TrailingWhitespace", { bg = "#ff3030", ctermbg = 1 })
end

local function show_trailing_whitespace()
  local win = api.nvim_get_current_win()

  local ok, match_id = pcall(api.nvim_win_get_var, win, "trailing_whitespace_match")
  if ok and type(match_id) == "number" then
    pcall(fn.matchdelete, match_id)
    pcall(api.nvim_win_del_var, win, "trailing_whitespace_match")
  end

  local buf = api.nvim_win_get_buf(win)
  if vim.bo[buf].buftype ~= "" then
    return
  end

  local pattern = vim.fn.mode() == "i" and [[\s\+\%#\@<!$]] or [[\s\+$]]
  local new_match_id = fn.matchadd("TrailingWhitespace", pattern)
  api.nvim_win_set_var(win, "trailing_whitespace_match", new_match_id)
end

local function trim_trailing_whitespace()
  local view = fn.winsaveview()
  vim.cmd([[silent keepjumps keeppatterns %s/\s\+$//e]])
  fn.winrestview(view)
end


-- Native replacement for tabline.vim.
local function tabline_escape(value)
  return value:gsub("%%", "%%%%")
end

function _G.config_tabline()
  local current_tab = api.nvim_get_current_tabpage()
  local parts = {}

  for index, tabpage in ipairs(api.nvim_list_tabpages()) do
    local win = api.nvim_tabpage_get_win(tabpage)
    local buf = api.nvim_win_get_buf(win)
    local name = api.nvim_buf_get_name(buf)
    local label = fn.fnamemodify(name, ":t")

    if label == "" then
      label = "[No Name]"
    end
    if vim.bo[buf].modified then
      label = label .. "+"
    end

    local highlight = tabpage == current_tab and "%#TabLineSel#" or "%#TabLine#"
    parts[#parts + 1] = string.format("%%%dT%s %d:%s ", index, highlight, index, tabline_escape(label))
  end

  parts[#parts + 1] = "%#TabLineFill#%T"
  return table.concat(parts)
end

opt.tabline = "%!v:lua.config_tabline()"


-- Keep sessions outside the repo so a checkout cannot smuggle in a malicious
-- Session.vim file.
local function session_dir()
  return vim.fs.joinpath(fn.stdpath("state"), "sessions")
end

local function project_session_path()
  local cwd = vim.fs.normalize(uv.cwd())
  local base = vim.fs.basename(cwd)
  local safe = base:gsub("[^%w._-]", "_")
  local hash = fn.sha256(cwd):sub(1, 8)
  return vim.fs.joinpath(session_dir(), string.format("%s-%s.vim", safe, hash))
end

local function ensure_session_dir()
  fn.mkdir(session_dir(), "p")
end

local function load_project_session()
  if fn.argc() ~= 0 then
    return
  end

  local path = project_session_path()
  if fn.filereadable(path) == 1 then
    vim.cmd("silent source " .. fn.fnameescape(path))
  end
end

local function session_start()
  ensure_session_dir()
  vim.cmd("Obsession " .. fn.fnameescape(project_session_path()))
end

local function session_stop()
  if vim.g.this_obsession then
    vim.cmd("Obsession")
  end
end

local function session_delete()
  local path = project_session_path()
  if vim.g.this_obsession == path or vim.v.this_session == path then
    vim.cmd("silent! Obsession!")
  end
  if fn.filereadable(path) == 1 then
    fn.delete(path)
  end
end


api.nvim_create_user_command("CtrlP", ctrlp_files, { desc = "Project files picker" })
api.nvim_create_user_command("CtrlPBuffer", function()
  require("fzf-lua").buffers()
end, { desc = "Buffer picker" })
api.nvim_create_user_command("CtrlPMRUFiles", function()
  require("fzf-lua").oldfiles()
end, { desc = "Recent files picker" })
api.nvim_create_user_command("TrimTrailingWhitespace", trim_trailing_whitespace, {
  desc = "Trim trailing whitespace in the current buffer",
})
api.nvim_create_user_command("SessionStart", session_start, { desc = "Start session tracking for this project" })
api.nvim_create_user_command("SessionStop", session_stop, { desc = "Pause session tracking for this project" })
api.nvim_create_user_command("SessionDelete", session_delete, {
  desc = "Delete the tracked session file for this project",
})

local map = vim.keymap.set


-- User Interface
map("n", "<Space>", "i <Esc>")
map("i", "jk", "<Esc>")
map("n", "<leader>h", "<Cmd>nohlsearch<CR>")
map("n", "<C-p>", ctrlp_files, { desc = "Project files picker" })
map({ "n", "x", "o" }, "<F5>", function()
  vim.opt_local.spell = not vim.opt_local.spell:get()
end)
map({ "n", "x", "o" }, "<F6>", "<Cmd>checktime<CR>")
map("n", "<leader>s", "a<C-X><C-S>")
map({ "n", "x", "o" }, "<leader>j", function()
  require("flash").jump()
end, { desc = "Flash jump" })
map({ "n", "x", "o" }, "<leader>J", function()
  require("flash").treesitter()
end, { desc = "Flash treesitter" })
map("n", "<leader>tc", "<Cmd>tabclose<CR>")
map("n", "<leader>te", ":tabedit ")
map("n", "<leader>tn", "<Cmd>tabnew<CR>")
map("n", "<leader>tf", "<Cmd>tabfirst<CR>")
map("n", "<leader>tl", "<Cmd>tablast<CR>")
map("n", "<leader>to", "<Cmd>tabonly<CR>")
map("n", "<leader>tg", ":tabmove ")

set_trailing_whitespace_highlight()
show_trailing_whitespace()


-- File Specific
local groups = {
  make = api.nvim_create_augroup("config_make", { clear = true }),
  git = api.nvim_create_augroup("config_git", { clear = true }),
  text = api.nvim_create_augroup("config_text", { clear = true }),
  clang = api.nvim_create_augroup("config_clang", { clear = true }),
  whitespace = api.nvim_create_augroup("config_trailing_whitespace", { clear = true }),
  session = api.nvim_create_augroup("config_session", { clear = true }),
}

api.nvim_create_autocmd("FileType", {
  group = groups.make,
  pattern = "make",
  callback = function()
    vim.opt_local.expandtab = false
  end,
})

api.nvim_create_autocmd("FileType", {
  group = groups.git,
  pattern = "gitcommit",
  callback = function()
    -- Preserve the original Vimscript behavior: global guides plus an
    -- absolute guide at column 50 for commit messages.
    vim.opt_local.colorcolumn = { "+0", "80", "50" }
  end,
})

api.nvim_create_autocmd("FileType", {
  group = groups.text,
  pattern = { "text", "markdown", "gitcommit", "hgcommit", "svn" },
  callback = function()
    vim.opt_local.spell = true
  end,
})

api.nvim_create_autocmd({ "BufNewFile", "BufRead" }, {
  group = groups.clang,
  pattern = { ".clang-format", ".clang-tidy" },
  callback = function()
    vim.bo.syntax = "yaml"
  end,
})


-- C-style line comments for these languages.
api.nvim_create_autocmd("FileType", {
  group = groups.clang,
  pattern = { "c", "cpp", "java" },
  callback = function()
    vim.opt_local.commentstring = "// %s"
  end,
})

api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "InsertEnter", "InsertLeave" }, {
  group = groups.whitespace,
  callback = show_trailing_whitespace,
})

api.nvim_create_autocmd("ColorScheme", {
  group = groups.whitespace,
  callback = function()
    set_trailing_whitespace_highlight()
    show_trailing_whitespace()
  end,
})


-- Final
api.nvim_create_autocmd("VimEnter", {
  group = groups.session,
  nested = true,
  callback = load_project_session,
})

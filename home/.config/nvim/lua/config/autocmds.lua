-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua

-- Reload buffers that changed on disk (e.g. edited by opencode in another pane).
-- 'autoread' only acts when :checktime runs, and LazyVim only runs it on focus
-- and terminal events, so also run it when entering a buffer and when idle
-- (CursorHold fires after 'updatetime'). Buffers with unsaved edits are never
-- overwritten: nvim warns instead.
vim.o.autoread = true
vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained", "CursorHold", "CursorHoldI" }, {
  group = vim.api.nvim_create_augroup("autoreload_files", { clear = true }),
  callback = function()
    -- :checktime is not allowed in the command-line window or while typing a command.
    if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
      -- Scheduled so it runs after the autocmd finishes: nvim skips timestamp
      -- checks while an autocmd is still executing.
      vim.schedule(function()
        if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
          vim.cmd("checktime")
        end
      end)
    end
  end,
})
vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = vim.api.nvim_create_augroup("autoreload_notify", { clear = true }),
  callback = function(ev)
    local name = vim.fn.fnamemodify(ev.file, ":~:.")
    if vim.bo[ev.buf].modified then
      vim.notify(name .. " changed on disk but has unsaved edits; not reloaded", vim.log.levels.WARN)
    else
      vim.notify("Reloaded " .. name .. " (changed on disk)", vim.log.levels.INFO)
    end
  end,
})

-- LazyVim's default is nowrap, but its wrap_spell autocmd turns wrap on for
-- text, markdown, gitcommit and similar files. This FileType autocmd is created
-- after LazyVim's, so it runs later and wins. Spell checking is left alone.
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("nowrap_files", { clear = true }),
  callback = function(ev)
    if vim.bo[ev.buf].buftype == "" and vim.bo[ev.buf].modifiable then
      vim.opt_local.wrap = false
    end
  end,
})

-- LazyVim sets conceallevel=2, and markdown's treesitter highlights use it to
-- hide the backticks around `inline code`, ``` fences, emphasis markers and link
-- URLs (revealed only on the cursor line). Keep all of that drawn by dropping the
-- conceal directives from those queries. conceallevel itself stays on, because
-- snacks.nvim conceals the LaTeX source under rendered math images.
local function show_markdown_syntax()
  require("lazy").load({ plugins = { "nvim-treesitter" } }) -- its queries match its parsers
  for _, lang in ipairs({ "markdown", "markdown_inline" }) do
    local src = {}
    for _, file in ipairs(vim.treesitter.query.get_files(lang, "highlights")) do
      src[#src + 1] = table.concat(vim.fn.readfile(file), "\n")
    end
    local query = table.concat(src, "\n"):gsub('%(#set! conceal[_%w]* ".-"%)', "")
    vim.treesitter.query.set(lang, "highlights", query)
  end
  -- Buffers opened before this ran still hold the old query.
  for buf in pairs(vim.treesitter.highlighter.active) do
    if vim.bo[buf].filetype:find("^markdown") then
      vim.treesitter.stop(buf)
      vim.treesitter.start(buf)
    end
  end
end
show_markdown_syntax()

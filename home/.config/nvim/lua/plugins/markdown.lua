-- Markdown rendering in the terminal.
-- snacks.nvim draws math ($...$, $$...$$) and linked images as real images over
-- the Kitty graphics protocol (Ghostty, through tmux passthrough). It needs
-- pdflatex and magick from flake.nix; :checkhealth snacks shows what's missing.
-- render-markdown.nvim styles headings, tables, lists and code blocks.

-- Under tmux, snacks asks the terminal for its name, but tmux answers for
-- itself, so Ghostty is never detected. Ask tmux which terminal the client uses.
-- SNACKS_SSH makes snacks send the image data rather than a file path: the
-- client may be on another machine (Mac -> ssh -> docker exec), where that
-- path doesn't exist, and snacks only knows that from SSH_* variables.
local function detect_ghostty_through_tmux()
  local client = vim.fn.system({ "tmux", "display-message", "-p", "#{client_termname} #{client_termtype}" })
  if vim.v.shell_error == 0 and client:lower():find("ghostty") then
    vim.env.SNACKS_GHOSTTY = "1"
    vim.env.SNACKS_SSH = vim.env.SNACKS_SSH or "1"
  end
end

-- A pty from `docker exec` reports rows and columns but 0 pixels, which makes
-- snacks size every image to nothing. Use snacks' own 9x18 cell guess instead;
-- images come out a little off-scale but correct.
local function fallback_cell_size()
  local terminal = require("snacks.image.terminal")
  local size = terminal.size
  terminal.size = function()
    local s = size()
    if s.cell_width == 0 or s.cell_height == 0 then
      s.cell_width, s.cell_height, s.scale = 9, 18, 9 / 8
      s.width, s.height = s.columns * 9, s.rows * 18
    end
    return s
  end
end

return {
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      opts.image = { enabled = true }
      if vim.env.TMUX and not vim.env.SNACKS_GHOSTTY then
        detect_ghostty_through_tmux()
      end
      fallback_cell_size()
    end,
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      -- Math is snacks' job; this one would only add a Unicode approximation.
      latex = { enabled = false },
      -- autocmds.lua keeps markdown at conceallevel=0 so backticks stay visible.
      win_options = { conceallevel = { rendered = 0 } },
    },
  },
}

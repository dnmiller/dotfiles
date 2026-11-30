-- Markdown rendering in the terminal.
-- snacks.nvim draws math ($...$, $$...$$) and linked images as real images over
-- the Kitty graphics protocol (Ghostty, through tmux passthrough). It needs
-- pdflatex and magick from flake.nix; :checkhealth snacks shows what's missing.
-- render-markdown.nvim styles headings, tables, lists and code blocks.

-- Under tmux, snacks asks the terminal for its name, but tmux answers for
-- itself, so Ghostty is never detected. Ask tmux which terminal the client uses.
-- In the dev-env tmux container, tmux runs on the host and each pane passes
-- that answer in as DEV_ENV_TMUX_CLIENT_TERM (see dev_env_tmux.sh).
local function tmux_client_term()
  if vim.env.DEV_ENV_TMUX_CLIENT_TERM then
    return vim.env.DEV_ENV_TMUX_CLIENT_TERM
  end
  if vim.env.TMUX then
    local client = vim.fn.system({ "tmux", "display-message", "-p", "#{client_termname} #{client_termtype}" })
    return vim.v.shell_error == 0 and client or nil
  end
end

-- SNACKS_SSH makes snacks send the image data rather than a file path: the
-- client may be on another machine (Mac -> ssh -> docker exec), where that
-- path doesn't exist, and snacks only knows that from SSH_* variables.
local function detect_ghostty_through_tmux()
  local client = tmux_client_term()
  if not (client and client:lower():find("ghostty")) then
    return
  end
  vim.env.SNACKS_GHOSTTY = "1"
  vim.env.SNACKS_SSH = vim.env.SNACKS_SSH or "1"
  -- snacks wraps its escape codes for tmux passthrough only when $TMUX is set.
  if not vim.env.TMUX then
    require("snacks.image.terminal").transform = function(data)
      return "\027Ptmux;" .. data:gsub("\027", "\027\027") .. "\027\\"
    end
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

-- snacks wraps every formula in \[...\] and trims the image to its ink, then
-- stretches inline math to one text row, so a lone $x$ came out about twice
-- as big as $q_m = S q$. Typeset each formula as a box with a \mathstrut
-- instead, and keep that box (no -trim), so simple formulas share a height.
-- \mbox keeps long formulas on one line, as display math would.
local math_tpl = [[
  \documentclass[preview,border=0pt,varwidth,12pt]{standalone}
  \usepackage{${packages}}
  \begin{document}
  \renewcommand\[{\noindent\mbox\bgroup$\displaystyle\mathstrut}
  \renewcommand\]{$\egroup}
  ${header}
  { \${font_size} \selectfont
    \color[HTML]{${color}}
  ${content}}
  \end{document}]]

-- Inline math is squeezed to one row, but display math is drawn at its natural
-- size, about twice as big. Size every formula image so that one \mathstrut
-- (1em, and \Large in the 12pt class is 17.28pt) is one text row, so display
-- and inline math match. The 0.95 keeps an image exactly that tall from
-- rounding up to two rows.
local strut_pt = 17.28
local function math_rows_match_text()
  local util = require("snacks.image.util")
  local fit = util.fit
  util.fit = function(file, cells, opts)
    local info = opts and opts.info
    if not (info and file:find("%.math%.png$") and info.dpi.height > 0) then
      return fit(file, cells, opts)
    end
    local t = require("snacks.image.terminal").size()
    local rows = info.size.height / info.dpi.height * 72 / strut_pt * 0.95
    local height = rows * t.cell_height
    local px = 96 * t.scale -- fit() turns size / dpi * 96 * scale into pixels
    return fit(file, cells, {
      info = {
        size = { width = height * info.size.width / info.size.height, height = height },
        dpi = { width = px, height = px },
      },
    })
  end
end

return {
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      opts.image = {
        enabled = true,
        math = { latex = { tpl = math_tpl } },
        convert = { magick = { math = { "-density", 192, "{src}[{page}]" } } },
      }
      if not vim.env.SNACKS_GHOSTTY then
        detect_ghostty_through_tmux()
      end
      fallback_cell_size()
      math_rows_match_text()
    end,
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      -- Math is snacks' job; this one would only add a Unicode approximation.
      latex = { enabled = false },
      -- Keep ``` fence lines visible, like the rest of the markdown syntax
      -- (see autocmds.lua).
      code = { border = "none", conceal_delimiters = false },
    },
  },
}

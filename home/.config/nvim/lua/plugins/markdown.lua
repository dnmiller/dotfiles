-- Markdown rendering in the terminal.
-- snacks.nvim draws math ($...$, $$...$$) and linked images as real images over
-- the Kitty graphics protocol (Ghostty, through tmux passthrough). It needs
-- tectonic and magick from flake.nix; :checkhealth snacks shows what's missing.
-- render-markdown.nvim styles headings, tables, lists and code blocks.
return {
  { "folke/snacks.nvim", opts = { image = { enabled = true } } },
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

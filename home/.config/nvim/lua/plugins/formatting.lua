-- <leader>cf formats the buffer (or visual selection) and LazyVim also formats
-- on save (<leader>uf toggles it). LazyVim only has formatters wired up for the
-- filetypes of enabled extras, so declare them here.
--
-- Prettier finds .prettierrc* / prettier.config.{js,cjs,mjs,ts} on its own, but
-- not nonstandard names like prettier.config.md.cjs, which repos pass with
-- `--config`. Some repos keep one config per file type: each "kind" below looks
-- for prettier.config.<kind>.cjs upward from the buffer and passes it
-- explicitly. Without that file the formatter behaves like plain prettier.
--
-- Such repos also pin prettier for CI, and versions format differently (3.x
-- breaks lines inside inline $math$ in markdown, 2.x doesn't), so use the
-- repo's pinned install from one of these dirs, relative to the config file.
local pinned_dirs = { "infra/bazel/js" }

local kinds = {
  js = {
    "javascript",
    "javascriptreact",
    "typescript",
    "typescriptreact",
    "json",
    "jsonc",
  },
  md = { "markdown", "markdown.mdx" },
  xml = { "xml", "xsd", "xslt" },
}

local warned = {}

-- Directory holding the repo's pinned node_modules for `config`, if installed.
local function pinned_dir(config)
  local root = vim.fs.dirname(config)
  for _, dir in ipairs(pinned_dirs) do
    local path = vim.fs.joinpath(root, dir)
    if vim.uv.fs_stat(vim.fs.joinpath(path, "node_modules/.bin/prettier")) then
      return path
    end
    if vim.uv.fs_stat(vim.fs.joinpath(path, "package.json")) and not warned[path] then
      warned[path] = true
      vim.notify(
        ("Prettier pinned in %s isn't installed; formatting with Mason's, which may differ from CI.\nRun: (cd %s && npm ci)"):format(path, path),
        vim.log.levels.WARN
      )
    end
  end
end

local formatters = {}
local formatters_by_ft = {}
for kind, filetypes in pairs(kinds) do
  local name = "prettier_" .. kind
  local config_name = ("prettier.config.%s.cjs"):format(kind)
  local function find_config(ctx)
    return vim.fs.find(config_name, { path = ctx.dirname, upward = true })[1]
  end
  local function find_pinned(ctx)
    local config = find_config(ctx)
    return config and pinned_dir(config)
  end
  formatters[name] = {
    inherit = "prettier",
    command = function(self, ctx)
      local dir = find_pinned(ctx)
      return dir and vim.fs.joinpath(dir, "node_modules/.bin/prettier") or require("conform.formatters.prettier").command(self, ctx)
    end,
    -- Plugins such as @prettier/plugin-xml resolve from NODE_PATH, as in CI.
    env = function(_, ctx)
      local dir = find_pinned(ctx)
      return dir and { NODE_PATH = vim.fs.joinpath(dir, "node_modules") } or {}
    end,
    prepend_args = function(_, ctx)
      local config = find_config(ctx)
      return config and { "--config", config } or {}
    end,
  }
  for _, ft in ipairs(filetypes) do
    formatters_by_ft[ft] = { name }
  end
end

return {
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = formatters_by_ft,
      formatters = formatters,
    },
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, { "prettier" })
    end,
  },
}

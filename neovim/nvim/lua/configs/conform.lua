-- conform's prettier resolves ./node_modules/.bin/prettier first and sets cwd,
-- so a project's own prettier version and .prettierrc are what actually run.
local prettier = { "prettier" }

local options = {
  formatters_by_ft = {
    lua = { "stylua" },
    cs = { "csharpier" },
    rust = { "rustfmt" },

    javascript = prettier,
    javascriptreact = prettier,
    typescript = prettier,
    typescriptreact = prettier,
    json = prettier,
    jsonc = prettier,
    css = prettier,
    scss = prettier,
    html = prettier,
    yaml = prettier,
    markdown = prettier,
  },

  --format_on_save = {
  -- These options will be passed to conform.format()
  --  timeout_ms = 500,
  --  lsp_fallback = true,
  --},
}

return options

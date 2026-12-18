require("nvchad.configs.lspconfig").defaults()

-- Override NvChad's diagnostic config
vim.diagnostic.config {
  underline = true,
  virtual_text = { prefix = "" },
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "E",
      [vim.diagnostic.severity.WARN]  = "W",
      [vim.diagnostic.severity.INFO]  = "I",
      [vim.diagnostic.severity.HINT]  = "H",
    },
  },
  update_in_insert = false,
}

local servers = { "html", "cssls", "ts_ls" }

local nvlsp = require "nvchad.configs.lspconfig"
vim.lsp.enable(servers)

vim.lsp.config("eslint", {
  cmd = {
    vim.fn.expand "~/.local/share/nvim/mason/bin/vscode-eslint-language-server",
    "--stdio",
  },
  -- nvim 0.11 root_dir: receives (bufnr, on_dir) — must call on_dir(path)
  root_dir = function(bufnr, on_dir)
    local fname = vim.api.nvim_buf_get_name(bufnr)
    local util = require "lspconfig.util"
    local root = util.find_git_ancestor(fname)
      or util.root_pattern(
        ".eslintrc",
        ".eslintrc.js",
        ".eslintrc.cjs",
        ".eslintrc.json",
        ".eslintrc.yaml",
        ".eslintrc.yml",
        "eslint.config.js",
        "eslint.config.mjs",
        "eslint.config.cjs",
        "package.json"
      )(fname)
      or vim.fn.getcwd()
    on_dir(root)
  end,
  settings = {
    workingDirectory = { mode = "auto" },
    run = "onType",
    experimental = { useFlatConfig = false },
  },
})
vim.lsp.enable "eslint"

vim.lsp.enable "rust_analyzer"

-- csharp with csharp-ls
-- vim.lsp.enable('csharp_ls')
-- vim.lsp.enable('omnisharp')
vim.lsp.config("roslyn", {})


-- WebStorm-style "find usages": big centred float, results left, live code preview right
local picker = require "custom.picker"
local lsp_picker = picker.big

-- Buffer-local LSP maps are created on LspAttach, but nothing removes them on
-- LspDetach. A buffer that loses its client therefore keeps working keys that
-- fail with "no client attached" - and hover, code actions and diagnostics go
-- quietly dead too. Heal the buffer centrally rather than guarding each
-- mapping, so anything LSP-backed benefits and new maps need no special care.
local function heal_lsp(bufnr)
  if not bufnr or not vim.api.nvim_buf_is_loaded(bufnr) then return end
  if vim.bo[bufnr].buftype ~= "" then return end
  if #vim.lsp.get_clients { bufnr = bufnr } > 0 then return end

  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then return end
  local ft = vim.bo[bufnr].filetype

  for _, c in ipairs(vim.lsp.get_clients()) do
    local cfg = c.config or {}
    local root = cfg.root_dir
    local ft_ok = not cfg.filetypes or vim.tbl_contains(cfg.filetypes, ft)
    if root and ft_ok and not c:is_stopped() and name:sub(1, #root) == root then
      if vim.lsp.buf_attach_client(bufnr, c.id) then
        vim.notify(("re-attached %s to this buffer"):format(c.name), vim.log.levels.INFO)
      end
    end
  end
end

-- LspDetach catches it the moment it happens; BufEnter catches anything that
-- slipped through while the buffer was not focused. Scheduled so the detach
-- has finished and the buffer state is settled before we look.
vim.api.nvim_create_autocmd({ "LspDetach", "BufEnter" }, {
  callback = function(args) vim.schedule(function() heal_lsp(args.buf) end) end,
})

-- LSP navigation, mapped globally like Neovim 0.11's own grr/gri/grn rather
-- than buffer-locally on LspAttach - global maps cannot go stale when a client
-- detaches, and adding another one here needs no extra care.
local builtin = require "telescope.builtin"
local map = vim.keymap.set

map("n", "gd", function()
  vim.lsp.buf.definition {
    on_list = function(options)
      local items = options.items
      if #items == 0 then return end
      local first_file = items[1].filename
      local all_same_file = true
      for _, item in ipairs(items) do
        if item.filename ~= first_file then
          all_same_file = false
          break
        end
      end
      vim.fn.setqflist({}, " ", options)
      if all_same_file then
        vim.cmd "cfirst"
      else
        builtin.quickfix(picker.with { prompt_title = "Definitions" })
      end
    end,
  }
end, { desc = "Go to definition" })

map("n", "gr", function() builtin.lsp_references(lsp_picker) end, { desc = "Find references" })
map("n", "gi", function() builtin.lsp_implementations(lsp_picker) end, { desc = "Go to implementation" })

-- NvChad maps gd buffer-locally in its own LspAttach, and buffer-local beats
-- global - so drop its copy and let ours through. It does not map gr or gi.
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args) pcall(vim.keymap.del, "n", "gd", { buffer = args.buf }) end,
})

-- read :h vim.lsp.config for changing options of lsp servers

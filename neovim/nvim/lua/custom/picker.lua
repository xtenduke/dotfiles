-- Shared Telescope layout: big centred float, results left, live code preview right.
-- Used by the LSP navigation pickers (gd/gr/gi) and the diagnostics list.
local M = {}

M.big = {
  layout_strategy = "horizontal",
  layout_config = {
    width = 0.92,
    height = 0.85,
    preview_width = 0.6,
    prompt_position = "top",
  },
  sorting_strategy = "ascending",
  borderchars = {
    prompt = { "─", "│", " ", "│", "╭", "╮", "│", "│" },
    results = { "─", "│", "─", "│", "├", "┤", "╯", "╰" },
    preview = { "─", "│", "─", "│", "╭", "╮", "╯", "╰" },
  },
  -- Show the surrounding code on each row, not just the path
  show_line = true,
  trim_text = true,
  fname_width = 45,
  path_display = { "truncate" },
}

-- M.big plus per-picker overrides (title, severity filters, ...)
function M.with(opts) return vim.tbl_extend("force", M.big, opts or {}) end

return M

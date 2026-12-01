-- Project-wide diagnostics.
--
-- LSP only ever reports on documents it has been told about (didOpen), so
-- vim.diagnostic can't see files you haven't visited. We show those instantly,
-- then run `tsc --noEmit` over the whole project in the background and merge
-- its results into the open picker when they land.
local pickers = require "telescope.pickers"
local finders = require "telescope.finders"
local make_entry = require "telescope.make_entry"
local conf = require("telescope.config").values
local layout = require "custom.picker"

local M = {}

local running -- vim.SystemObj for the in-flight tsc run, so we can cancel it

local severity_rank = { E = 1, W = 2, I = 3, N = 4 }

local function filename_of(item)
  if item.filename then return item.filename end
  if item.bufnr and vim.api.nvim_buf_is_valid(item.bufnr) then return vim.api.nvim_buf_get_name(item.bufnr) end
  return ""
end

-- Errors first, then by file, then by position
local function sorted(items)
  table.sort(items, function(a, b)
    local ra, rb = severity_rank[a.type] or 9, severity_rank[b.type] or 9
    if ra ~= rb then return ra < rb end
    local na, nb = filename_of(a), filename_of(b)
    if na ~= nb then return na < nb end
    if (a.lnum or 0) ~= (b.lnum or 0) then return (a.lnum or 0) < (b.lnum or 0) end
    return (a.col or 0) < (b.col or 0)
  end)
  return items
end

local function key(item) return string.format("%s:%d:%d", filename_of(item), item.lnum or 0, item.col or 0) end

-- Nearest tsconfig.json at or above the current buffer
local function find_tsconfig(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr or 0)
  local dir = name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
  return vim.fs.find("tsconfig.json", { upward = true, path = dir, type = "file" })[1]
end

-- Prefer the project's own tsc over a global one, so we match its TypeScript version
local function find_tsc(root)
  for dir in vim.fs.parents(root .. "/.") do
    local bin = dir .. "/node_modules/.bin/tsc"
    if vim.uv.fs_stat(bin) then return bin end
  end
  if vim.fn.executable "tsc" == 1 then return "tsc" end
  return nil
end

-- `path/to/file.ts(74,57): error TS2345: Argument of type ...`
local function parse(root, output)
  local items = {}
  for line in vim.gsplit(output or "", "\n", { plain = true }) do
    local file, lnum, col, kind, code, msg = line:match "^(.-)%((%d+),(%d+)%): (%a+) (TS%d+): (.*)$"
    if file then
      items[#items + 1] = {
        filename = vim.startswith(file, "/") and file or vim.fs.normalize(root .. "/" .. file),
        lnum = tonumber(lnum),
        col = tonumber(col),
        type = kind == "warning" and "W" or "E",
        text = code .. ": " .. msg,
      }
    end
  end
  return items
end

local function make_finder(items, opts)
  return finders.new_table {
    results = items,
    entry_maker = make_entry.gen_from_quickfix(opts),
  }
end

local function still_open(picker)
  return picker and picker.prompt_bufnr and vim.api.nvim_buf_is_valid(picker.prompt_bufnr)
end

local function update(picker, opts, items, title)
  if not still_open(picker) then return end
  picker:refresh(make_finder(items, opts), { reset_prompt = false })
  if picker.prompt_border then picker.prompt_border:change_title(title) end
end

-- Kick off tsc and fold its output into the already-open picker.
-- tsconfig is resolved by the caller: once the picker is open the current
-- buffer is telescope's unnamed prompt, so we'd lose the project root here.
local function scan(picker, opts, base, tsconfig)
  if running then
    running:kill(9)
    running = nil
  end

  if not tsconfig then return update(picker, opts, base, "Diagnostics (no tsconfig.json)") end

  local root = vim.fs.dirname(tsconfig)
  local tsc = find_tsc(root)
  if not tsc then return update(picker, opts, base, "Diagnostics (tsc not found)") end

  running = vim.system(
    { tsc, "--noEmit", "--pretty", "false", "-p", tsconfig },
    { cwd = root, text = true },
    function(res)
      running = nil
      vim.schedule(function()
        local found = parse(root, (res.stdout or "") .. (res.stderr or ""))
        local merged, seen = {}, {}
        for _, item in ipairs(base) do
          seen[key(item)] = true
          merged[#merged + 1] = item
        end
        -- LSP already covers open buffers; only add what it couldn't see
        for _, item in ipairs(found) do
          if not seen[key(item)] then
            seen[key(item)] = true
            merged[#merged + 1] = item
          end
        end
        update(picker, opts, sorted(merged), string.format("Diagnostics (%d, tsc found %d)", #merged, #found))
      end)
    end
  )
end

function M.open()
  local opts = layout.with { prompt_title = "Diagnostics (scanning project…)" }
  local base = sorted(vim.diagnostic.toqflist(vim.diagnostic.get()))
  local tsconfig = find_tsconfig(0) -- must happen before the picker steals the current buffer

  local picker = pickers.new(opts, {
    finder = make_finder(base, opts),
    sorter = conf.generic_sorter(opts),
    previewer = conf.qflist_previewer(opts),
  })
  picker:find()

  scan(picker, opts, base, tsconfig)
end

return M

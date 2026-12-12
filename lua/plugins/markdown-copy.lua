-- Double-click inside a fenced code block in Markdown to copy its contents
-- (without the ``` fences) to the system clipboard. Elsewhere, double-click
-- keeps its default behaviour (select a word).

-- Returns the text of the fenced code block at (row, col) in buf, or nil.
local function code_block_at(buf, row, col)
  local ok, node = pcall(vim.treesitter.get_node, {
    bufnr = buf,
    pos = { row, col },
    lang = "markdown",
    ignore_injections = true,
  })
  if not ok then return nil end
  while node and node:type() ~= "fenced_code_block" do
    node = node:parent()
  end
  if not node then return nil end
  local _, indent = node:range() -- fence column; strip it from each line
  for child in node:iter_children() do
    if child:type() == "code_fence_content" then
      local first, _, last, last_col = child:range()
      -- The range ends at the closing fence's indent: drop that partial line.
      local tail = vim.api.nvim_buf_get_lines(buf, last, last + 1, false)[1] or ""
      local stop = tail:sub(1, last_col):match "^%s*$" and last or last + 1
      local lines = vim.api.nvim_buf_get_lines(buf, first, stop, false)
      for i, line in ipairs(lines) do
        lines[i] = line:sub(math.min(#line:match "^%s*", indent) + 1)
      end
      return table.concat(lines, "\n")
    end
  end
  return "" -- empty block
end

-- Expression mapping: copy and swallow the click, or pass it through.
local function on_double_click()
  local mouse = vim.fn.getmousepos()
  local buf = mouse.winid ~= 0 and vim.api.nvim_win_get_buf(mouse.winid) or nil
  if buf and vim.bo[buf].filetype == "markdown" and mouse.line > 0 then
    local text = code_block_at(buf, mouse.line - 1, math.max(mouse.column - 1, 0))
    if text then
      vim.fn.setreg("+", text)
      local lines = select(2, text:gsub("\n", "")) + (text == "" and 0 or 1)
      vim.schedule(function() vim.notify(("Copied code block (%d lines)"):format(lines)) end)
      return ""
    end
  end
  return "<2-LeftMouse>"
end

---@type LazySpec
return {
  "AstroNvim/astrocore",
  ---@type AstroCoreOpts
  opts = {
    autocmds = {
      markdown_copy_code_block = {
        {
          event = "FileType",
          pattern = "markdown",
          desc = "Double-click a code block to copy it",
          callback = function(args)
            vim.keymap.set("n", "<2-LeftMouse>", on_double_click, {
              buffer = args.buf,
              expr = true,
              desc = "Copy code block under mouse",
            })
          end,
        },
      },
    },
  },
}

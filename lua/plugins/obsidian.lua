-- Notes created from a daily note (YYYY-MM-DD.md) go to notes/<date>/
local function note_path(spec)
  local date = "^%d%d%d%d%-%d%d%-%d%d$"
  local path = spec.dir / tostring(spec.id)
  local root = Obsidian.workspace.root
  local day = vim.fn.expand "%:t:r"
  if day:match(date) and not tostring(spec.id):match(date) and tostring(spec.dir) == tostring(root) then
    path = root / "notes" / day / tostring(spec.id)
  end
  return path:with_suffix(".md", true)
end

---@type LazySpec
return {
  "obsidian-nvim/obsidian.nvim",
  opts = function(_, opts)
    opts.note_path_func = note_path
    -- astrocommunity's spec still sets options obsidian.nvim deprecated, each
    -- a warning at startup. Its values matched the defaults: frontmatter is the
    -- default, URLs already open with vim.ui.open, and completion now comes
    -- from obsidian's built-in LSP server.
    opts.completion = nil
    opts.note_frontmatter_func = nil
    opts.follow_url_func = nil
    opts.legacy_commands = false -- `:Obsidian backlinks`, not `:ObsidianBacklinks`
    -- render-markdown draws checkboxes, links and callouts; obsidian's own UI
    -- would duplicate it and warns unless conceallevel is 1 or 2.
    opts.ui = vim.tbl_extend("force", opts.ui or {}, { enable = false })
    return opts
  end,
}

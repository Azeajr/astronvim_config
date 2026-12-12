-- Markdown editing helpers: aligned tables and continued/renumbered lists.

---@type LazySpec
return {
  {
    "dhruvasagar/vim-table-mode",
    ft = "markdown",
    init = function()
      vim.g.table_mode_corner = "|" -- Markdown-style separator rows (|---|)
      -- Default prefix <Leader>t clashes with AstroNvim's terminal maps.
      vim.g.table_mode_map_prefix = "<LocalLeader>t"
    end,
    config = function()
      -- Table mode on by default: typing | realigns the table as you go.
      local function enable(buf)
        vim.api.nvim_buf_call(buf, function() vim.cmd "silent TableModeEnable" end)
      end
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("markdown_table_mode", { clear = true }),
        pattern = "markdown",
        desc = "Enable table mode in Markdown",
        callback = function(args) enable(args.buf) end,
      })
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "markdown" then enable(buf) end
      end
    end,
  },
  {
    "bullets-vim/bullets.vim",
    ft = { "markdown", "text", "gitcommit" },
    init = function()
      vim.g.bullets_enabled_file_types = { "markdown", "text", "gitcommit" }
      vim.g.bullets_delete_last_bullet_if_empty = 1 -- Enter on an empty bullet ends the list
    end,
  },
}

return {
  "nvim-neo-tree/neo-tree.nvim",
  opts = {
    filesystem = {
      window = {
        mappings = {
          fe = {
            function() vim.cmd.ElfExplore() end,
            desc = "Explore ELF",
          },
        },
      },
    },
  },
}

-- :ElfExplore [file] inspects an existing ELF or picks a Cargo build from the workspace.
local api = vim.api
local views = {
  { "ELF header", "readelf", "-h" },
  { "Sections", "readelf", "-SW" },
  { "Segments", "readelf", "-lW" },
  { "Symbols", "readelf", "-sWC" },
  { "Relocations", "readelf", "-rW" },
  { "Disassembly", "objdump", "-dC", syntax = "asm" },
  { "Source + assembly", "objdump", "-dSlC", "--no-show-raw-insn", syntax = "asm" },
  { "Section sizes", "size", "-A" },
  { "DWARF info", "readelf", "--debug-dump=info" },
  { "DWARF lines", "readelf", "--debug-dump=decodedline" },
  { "Strings", "strings", "-a" },
  { "Hex", "xxd", syntax = "xxd" },
}

local function warn(message) vim.notify(message, vim.log.levels.WARN, { title = "ElfExplore" }) end

local function is_elf(path)
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" then return false end
  local file = io.open(path, "rb")
  if not file then return false end
  local magic = file:read(4)
  file:close()
  return magic == "\127ELF"
end

local function executable(tool)
  if tool == "xxd" then return vim.fn.exepath(tool) end
  -- Homebrew keeps GNU binutils off PATH. Apple's tools use different flags.
  for _, prefix in ipairs { "g", "/opt/homebrew/opt/binutils/bin/", "/usr/local/opt/binutils/bin/", "" } do
    local path = vim.fn.exepath(prefix .. tool)
    if path ~= "" and not (vim.fn.has "mac" == 1 and vim.startswith(path, "/usr/bin/")) then return path end
  end
  return ""
end

local function inspect(path, view)
  local tool = executable(view[2])
  if tool == "" then
    local package_name = view[2] == "xxd" and "xxd" or "GNU binutils"
    return warn("Missing " .. view[2] .. ". Install " .. package_name .. " to use this view.")
  end
  local cmd = { tool }
  vim.list_extend(cmd, view, 3)
  table.insert(cmd, path)

  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_name(buf, ("elf://%d%s/%s"):format(buf, path, view[1]))
  vim.b[buf].elf_path = path
  local bo = vim.bo[buf]
  bo.bufhidden = "wipe"
  bo.undolevels = -1
  -- Keep source filetype hooks off disassembly and hex output.
  bo.filetype = "elf"
  if view.syntax then bo.syntax = view.syntax end
  bo.modifiable = false
  bo.readonly = true
  local win = api.nvim_open_win(buf, true, { split = "right" })
  vim.wo[win].wrap = false

  local function replace(lines)
    bo.readonly = false
    bo.modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    bo.modifiable = false
    bo.readonly = true
  end

  local job
  local function refresh()
    if job then return end
    local ok, process = pcall(
      vim.system,
      cmd,
      { text = true },
      vim.schedule_wrap(function(result)
        job = nil
        if not api.nvim_buf_is_valid(buf) then return end
        local output = result.stdout or ""
        if result.code ~= 0 or result.signal ~= 0 then
          output = ("%s exited with %d\n%s"):format(view[2], result.code, result.stderr)
        elseif result.stderr ~= "" then
          warn(vim.trim(result.stderr))
        end
        if output == "" then output = "No output for " .. view[1] end
        replace(vim.split(output:gsub("\n$", ""), "\n", { plain = true }))
      end)
    )
    if ok then
      job = process
    else
      replace(vim.split(tostring(process), "\n", { plain = true }))
    end
  end

  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    callback = function()
      if job then job:kill(15) end
    end,
  })
  vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buf, desc = "Close ELF view" })
  vim.keymap.set("n", "r", refresh, { buffer = buf, desc = "Refresh ELF view" })
  if view[1] == "Sections" then
    vim.keymap.set("n", "<CR>", function()
      local index = api.nvim_get_current_line():match "^%s*%[%s*(%d+)%]"
      if index then inspect(path, { "Section " .. index, "readelf", "-x", index }) end
    end, { buffer = buf, desc = "Hex dump section" })
  end
  replace { "Running " .. view[2] .. "…" }
  refresh()
end

local function choose_view(path)
  if not is_elf(path) then return warn("Expected a readable ELF file at " .. path) end
  vim.ui.select(views, {
    prompt = "ELF · " .. vim.fn.fnamemodify(path, ":~:."),
    format_item = function(view) return ("%-20s %s"):format(view[1], table.concat(view, " ", 2)) end,
  }, function(view)
    if view then inspect(path, view) end
  end)
end

local function choose_build(target)
  local builds = {}
  local function scan(dir)
    for name, kind in vim.fs.dir(dir) do
      -- Cargo also writes a hashed copy alongside some examples.
      local base, hash = name:match "^(.*)%-(%x+)$"
      local duplicate = hash and #hash == 16 and vim.uv.fs_stat(vim.fs.joinpath(dir, base))
      if kind == "file" and not duplicate then
        local file = vim.fs.joinpath(dir, name)
        if is_elf(file) then table.insert(builds, file) end
      end
    end
  end

  -- Cargo places native profiles directly under target, cross builds under a target triple.
  local roots = { target }
  for name, kind in vim.fs.dir(target) do
    if kind == "directory" and name ~= "debug" and name ~= "release" then
      table.insert(roots, vim.fs.joinpath(target, name))
    end
  end
  for _, root in ipairs(roots) do
    for _, profile in ipairs { "debug", "release" } do
      local dir = vim.fs.joinpath(root, profile)
      scan(dir)
      scan(vim.fs.joinpath(dir, "examples"))
    end
  end
  if #builds == 0 then
    return warn("No ELF builds under " .. target .. ". Build with Cargo or use :ElfExplore <file>")
  end
  table.sort(builds)
  vim.ui.select(builds, {
    prompt = "Cargo ELF builds",
    format_item = function(path) return vim.fs.relpath(target, path) end,
  }, function(file)
    if file then choose_view(file) end
  end)
end

api.nvim_create_user_command("ElfExplore", function(opts)
  if opts.args ~= "" then return choose_view(vim.fn.fnamemodify(opts.args, ":p")) end
  if vim.bo.filetype == "neo-tree" and vim.b.neo_tree_source == "filesystem" then
    local state = require("neo-tree.sources.manager").get_state_for_window()
    local node = state and state.tree and state.tree:get_node()
    if not node or node.type ~= "file" then return warn "Select an ELF file in Neo-tree" end
    return choose_view(node.path)
  end

  local file = vim.b.elf_path or api.nvim_buf_get_name(0)
  if is_elf(file) then return choose_view(file) end

  local root = vim.fs.root(0, "Cargo.toml") or vim.fs.root(vim.fn.getcwd(), "Cargo.toml")
  if not root or vim.fn.executable "cargo" == 0 then
    return vim.ui.input({ prompt = "ELF file: ", completion = "file" }, function(input)
      if input and input ~= "" then choose_view(vim.fn.fnamemodify(input, ":p")) end
    end)
  end

  local cmd = { "cargo", "metadata", "--offline", "--no-deps", "--format-version", "1" }
  vim.system(
    cmd,
    { cwd = root, text = true },
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then return warn(vim.trim(result.stderr)) end
      choose_build(vim.json.decode(result.stdout).target_directory)
    end)
  )
end, { nargs = "?", complete = "file", desc = "Inspect an ELF file or Cargo build" })

local function align_injected_indent(lines, ctx)
  local buf_lang = vim.treesitter.language.get_lang(vim.bo[ctx.buf].filetype)
  local text = table.concat(lines, "\n") .. "\n"
  local ok, parser = pcall(vim.treesitter.get_string_parser, text, buf_lang)
  if not ok then
    return lines
  end
  parser:parse(true)

  local new_lines = vim.deepcopy(lines)
  for lang, child in pairs(parser:children()) do
    if lang == "sql" then
      for _, ranges in ipairs(child:included_regions()) do
        for _, region in ipairs(ranges) do
          local start_row, _, _, end_row = region[1], region[2], region[3], region[4]
          local header_line = lines[start_row] or lines[start_row + 1] or ""
          local target_indent = header_line:match("^(%s*)") or ""

          local footer_line = lines[end_row + 1] or ""
          local footer_indent = footer_line:match("^(%s*)") or ""
          if #footer_indent > #target_indent then
            target_indent = footer_indent
          end

          if #target_indent > 0 then
            local content_start = start_row + 1
            local content_end = end_row
            local needs_indent = false
            for lnum = content_start, content_end do
              local l = lines[lnum]
              if l and l ~= "" and not vim.startswith(l, target_indent) then
                needs_indent = true
                break
              end
            end
            if needs_indent then
              for lnum = content_start, content_end do
                local l = new_lines[lnum]
                if l and l ~= "" then
                  new_lines[lnum] = target_indent .. l
                end
              end
            end
          end
        end
      end
    end
  end
  return new_lines
end

return {
  "stevearc/conform.nvim",
  opts = {
    default_format_opts = {
      timeout_ms = 5000,
    },
    formatters_by_ft = {
      nix = { "alejandra" },
      rust = { "injected" },
      sql = { "sleek" },
      javascript = { "prettier" },
      typescript = { "prettier" },
      javascriptreact = { "prettier" },
      typescriptreact = { "prettier" },
      json = { "prettier" },
      jsonc = { "prettier" },
      css = { "prettier" },
      html = { "prettier" },
      yaml = { "prettier" },
      markdown = { "prettier" },
      graphql = { "prettier" },
    },
    formatters = {
      injected = {
        options = {
          ignore_errors = true,
        },
        format = function(self, ctx, lines, callback)
          local orig_injected = require("conform.formatters.injected")
          local pre_indented = align_injected_indent(lines, ctx)
          orig_injected.format(self, ctx, pre_indented, callback)
        end,
      },
      prettier = {
        -- Ensure conform uses the project's prettier from node_modules
        -- Falls back to global if not found
        command = function(self, bufnr)
          local util = require("conform.util")
          local cwd = vim.fn.getcwd()
          -- Try to find local prettier first
          local local_prettier = cwd .. "/node_modules/.bin/prettier"
          if vim.fn.executable(local_prettier) == 1 then
            return local_prettier
          end
          -- Try package root (for monorepo)
          local root = util.root_file({ "package.json", ".git" })(self, bufnr)
          if root then
            local root_prettier = root .. "/node_modules/.bin/prettier"
            if vim.fn.executable(root_prettier) == 1 then
              return root_prettier
            end
          end
          return "prettier"
        end,
      },
    },
  },
}

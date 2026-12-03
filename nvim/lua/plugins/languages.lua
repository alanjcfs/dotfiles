return {
	"mrcjkb/rustaceanvim",
	{
		"hat0uma/csvview.nvim", -- aligns CSV columns with virtual text; the file is unchanged
		cmd = { "CsvViewEnable", "CsvViewDisable", "CsvViewToggle", "CsvViewInfo" },
		init = function()
			-- Turn the aligned view on for every CSV/TSV buffer
			vim.api.nvim_create_autocmd("FileType", {
				pattern = { "csv", "tsv" },
				callback = function(args)
					require("csvview").enable(args.buf)
				end,
			})
		end,
		keys = {
			{ "<localleader>v", "<cmd>CsvViewToggle<CR>", ft = { "csv", "tsv" }, desc = "Toggle CSV view" },
		},
		opts = {
			keymaps = {
				textobject_field_inner = { "if", mode = { "o", "x" } },
				textobject_field_outer = { "af", mode = { "o", "x" } },
				jump_next_field_end = { "<Tab>", mode = { "n", "v" } },
				jump_prev_field_end = { "<S-Tab>", mode = { "n", "v" } },
				jump_next_row = { "<Enter>", mode = { "n", "v" } },
				jump_prev_row = { "<S-Enter>", mode = { "n", "v" } },
			},
		},
	},
	"tpope/vim-rails",
	"tpope/vim-markdown",
}

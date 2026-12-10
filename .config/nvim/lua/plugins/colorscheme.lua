vim.pack.add({
    { src = 'https://github.com/catppuccin/nvim', name = 'catppuccin' },
    'https://github.com/folke/tokyonight.nvim',
})

require('catppuccin').setup({
    flavour = 'mocha',
    transparent_background = true,
    float = {
        transparent = true,
        solid = false,
    },
})

require('tokyonight').setup({
    transparent = true,
    styles = {
        sidebars = 'transparent',
        floats = 'transparent',
    },
})

vim.cmd.colorscheme 'tokyonight-moon'
-- vim.cmd.colorscheme 'catppuccin-mocha'

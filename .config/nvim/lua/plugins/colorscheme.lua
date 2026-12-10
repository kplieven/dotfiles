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

local function read_theme()
    local path = vim.fn.expand('~/.config/theme/current/nvim')
    local ok, lines = pcall(vim.fn.readfile, path)
    if ok and lines[1] and vim.trim(lines[1]) ~= '' then
        return vim.trim(lines[1])
    end
    return 'tokyonight-moon'
end

local function apply_theme()
    local scheme = read_theme()
    if not pcall(vim.cmd.colorscheme, scheme) then
        vim.cmd.colorscheme('tokyonight-moon')
    end
end

apply_theme()

vim.api.nvim_create_autocmd('Signal', {
    pattern = 'SIGUSR1',
    callback = function()
        vim.schedule(apply_theme)
    end,
})

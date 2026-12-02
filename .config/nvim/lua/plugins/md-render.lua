if not vim.env.PUPPETEER_EXECUTABLE_PATH and vim.fn.executable('google-chrome') == 1 then
    vim.env.PUPPETEER_EXECUTABLE_PATH = vim.fn.exepath('google-chrome')
end

vim.pack.add({ 'https://github.com/delphinus/md-render.nvim' })

local group = vim.api.nvim_create_augroup('MdRenderLineNumbers', { clear = true })
vim.api.nvim_create_autocmd({ 'BufWinEnter', 'WinEnter' }, {
    group = group,
    callback = function(args)
        if not vim.b[args.buf].md_render then return end

        local win = vim.api.nvim_get_current_win()
        vim.schedule(function()
            if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == args.buf then
                vim.wo[win].number = true
            end
        end)
    end,
})

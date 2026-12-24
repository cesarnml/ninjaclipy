// The prompt for your agent, for anyone who'd rather check than trust.
document.querySelectorAll('.ask').forEach(b => b.addEventListener('click', async () => {
  try { await navigator.clipboard.writeText(b.dataset.q); b.textContent = 'Prompt copied. Paste it to your agent' } catch { location.href = 'https://github.com/cesarnml/ninjaclipy' }
}))

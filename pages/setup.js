(function () {
  const button = document.getElementById('copy-setup');
  const prompt = document.getElementById('setup-prompt');
  const status = document.getElementById('setup-status');
  if (!button || !prompt || !status) return;

  button.hidden = false;
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(prompt.value);
      status.textContent = button.dataset.copied;
    } catch {
      prompt.focus();
      prompt.select();
      status.textContent = button.dataset.manual;
    }
  });
})();

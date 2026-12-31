// Makes whole table rows clickable: a click anywhere in a row follows its `a[data-row-link]`. Clicks
// on other links, buttons and fields keep doing their own thing and so does selecting text.
//
// It listens on the document, so it needs no setup when Turbo or live poll replace the rows.
document.addEventListener('click', (event) => {
  if (event.defaultPrevented || event.button !== 0) return;
  if (event.target.closest('a, button, input, select, textarea, label, summary')) return;
  if (window.getSelection().toString()) return;

  const link = event.target.closest('tr')?.querySelector('a[data-row-link]');

  if (!link) return;

  if (event.metaKey || event.ctrlKey) {
    window.open(link.href, '_blank');
  } else {
    link.click();
  }
});

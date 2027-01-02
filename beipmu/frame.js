// In each window, before its own script: what MudForge gives a window, by way of the page around it.
window.mudforge = {
  onMessage(fn) { this.hear = fn; },
  send(event, data) { parent.panel.hear(frameElement.dataset.key, event, data); },
};
parent.panel.watch(window);

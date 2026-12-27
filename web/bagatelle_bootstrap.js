(() => {
  const hash = window.location.hash;
  // Keep ordinary Flutter routes intact. Capture only capability links,
  // including the legacy join route, before any app code is loaded.
  const invite = hash.match(/(?:^#|[?&])(bagatelle=[^&]*)/);
  let initialFragment = invite?.[1] ??
    (hash.startsWith('#/join/v1.') ? hash.slice(1) : null);
  if (initialFragment !== null) {
    window.history.replaceState(
      window.history.state, '', window.location.pathname + window.location.search
    );
  }

  window.__bagatelleConsumeInitialFragment = function() {
    const fragment = initialFragment;
    initialFragment = null;
    return fragment;
  };

  // Optional eviction protection, not a backup or a persistence guarantee.
  if (window.location.protocol === 'https:') {
    Promise.resolve()
      .then(() => window.navigator.storage?.persist?.())
      .catch(() => {});
  }

  // A present API is not proof that it works in this browser session.
  const available = (probe) => {
    try {
      return Boolean(probe());
    } catch {
      return false;
    }
  };
  window.__bagatelleProbeWebCapabilities = function() {
    return {
      secureContext: window.isSecureContext === true,
      subtleCrypto: available(() => window.crypto?.subtle),
      indexedDb: available(() => window.indexedDB?.open),
      webLocks: available(() => window.navigator.locks?.request),
      opfs: available(() => window.navigator.storage?.getDirectory)
    };
  };

  // Ask a background writer to close its stores. Never steal a lock: an
  // interrupted writer could still commit an encrypted snapshot after us.
  window.__bagatelleRequestWriterHandoff = function() {
    if (typeof BroadcastChannel === 'function') {
      const channel = new BroadcastChannel('bagatelle_tab_writer');
      channel.postMessage('release');
      channel.close();
    }
    return AbortSignal.timeout(2500);
  };

  window.__bagatelleListenForWriterHandoff = function(release) {
    if (typeof BroadcastChannel !== 'function') return () => {};
    const channel = new BroadcastChannel('bagatelle_tab_writer');
    channel.onmessage = event => {
      if (event.data === 'release' && document.visibilityState === 'hidden') {
        release();
      }
    };
    return () => channel.close();
  };

  window.__bagatelleCopyText = async function(text) {
    if (navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text);
      return;
    }
    // Kept for deliberate user clicks in local HTTP previews only.
    const previous = document.activeElement;
    const input = document.createElement('textarea');
    input.value = text;
    input.readOnly = true;
    input.style.cssText = 'position:fixed;left:0;top:0;opacity:0;pointer-events:none';
    document.body.append(input);
    try {
      input.select();
      input.setSelectionRange(0, input.value.length);
      if (!document.execCommand('copy')) throw new Error('Clipboard unavailable');
    } finally {
      input.remove();
      previous?.focus();
    }
  };

  window.__bagatelleDownloadBackup = function(bytes, name) {
    const url = URL.createObjectURL(new Blob([bytes], {type: 'application/octet-stream'}));
    const link = document.createElement('a');
    link.href = url;
    link.download = name;
    link.hidden = true;
    document.body.append(link);
    try {
      link.click();
    } finally {
      link.remove();
      setTimeout(() => URL.revokeObjectURL(url), 30_000);
    }
  };
})();

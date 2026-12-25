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
})();

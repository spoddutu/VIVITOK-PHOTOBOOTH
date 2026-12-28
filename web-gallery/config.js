/**
 * Gallery hosting config. Manifest keys match iOS uploader:
 *   sessions/{sessionId}/manifest.json  (flat index)
 * Public asset URLs inside manifest use PhotoBoothPublicAssetBaseURL.
 */
window.VIVITOK_GALLERY = {
  manifestURL(sessionId) {
    const base = "https://your-cdn.example";
    return `${base}/sessions/${sessionId}/manifest.json`;
  },
};
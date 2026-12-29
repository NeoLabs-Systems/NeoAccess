import 'external_url_stub.dart'
    if (dart.library.js_interop) 'external_url_web.dart'
    as impl;

/// Opens an external URL in a new browser tab on web, or returns false on
/// platforms without a direct browser hook so the caller can copy the link.
bool openExternalUrl(String url) => impl.openExternalUrl(url);

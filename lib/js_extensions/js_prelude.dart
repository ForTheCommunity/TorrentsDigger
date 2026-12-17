/// JavaScript bootstrap prelude injected before every external TorrentSource extension.
const String kJsExtensionPrelude = r'''
var module = { exports: {} };
var exports = module.exports;
var __tdRegisteredSource = null;

var __tdPendingRequests = {};
var __tdNextReqId = 0;

function __tdCallDartAsync(channel, payload) {
  return new Promise(function(resolve, reject) {
    var id = ++__tdNextReqId;
    __tdPendingRequests[id] = { resolve: resolve, reject: reject };
    sendMessage(channel, JSON.stringify({ id: id, payload: payload }));
  });
}

function __tdResolveAsync(id, isError, resultJson) {
  var entry = __tdPendingRequests[id];
  if (!entry) return;
  delete __tdPendingRequests[id];
  var parsed = null;
  if (resultJson !== null && resultJson !== undefined && resultJson !== '') {
    try {
      parsed = JSON.parse(resultJson);
    } catch (_) {
      parsed = resultJson;
    }
  }
  if (isError) {
    var msg = typeof parsed === 'string'
      ? parsed
      : (parsed && parsed.message ? parsed.message : JSON.stringify(parsed));
    entry.reject(new Error(msg || 'Unknown native error'));
  } else {
    entry.resolve(parsed);
  }
}

var Network = {
  get: function(url, headers) {
    return __tdCallDartAsync('td_network', {
      method: 'GET',
      url: String(url),
      headers: headers || {}
    });
  },
  post: function(url, body, headers) {
    return __tdCallDartAsync('td_network', {
      method: 'POST',
      url: String(url),
      body: body !== undefined && body !== null ? String(body) : '',
      headers: headers || {}
    });
  },
  send: function(method, url, headers, body) {
    return __tdCallDartAsync('td_network', {
      method: String(method || 'GET'),
      url: String(url),
      headers: headers || {},
      body: body !== undefined && body !== null ? String(body) : ''
    });
  }
};

function __tdHtmlCall(payload) {
  var raw = sendMessage('td_html', JSON.stringify(payload));
  if (typeof raw === 'string') {
    try {
      var parsed = JSON.parse(raw);
      if (parsed && typeof parsed === 'object' && Object.prototype.hasOwnProperty.call(parsed, 'v')) {
        return parsed.v;
      }
      return parsed;
    } catch (_) {
      return raw;
    }
  }
  return raw;
}

class HtmlElement {
  constructor(nodeId) {
    this._nodeId = nodeId;
  }

  get text() {
    if (this._nodeId === null || this._nodeId === undefined) return '';
    var res = __tdHtmlCall({ op: 'text', nodeId: this._nodeId });
    return (res !== null && res !== undefined) ? String(res) : '';
  }

  get ownText() {
    if (this._nodeId === null || this._nodeId === undefined) return '';
    var res = __tdHtmlCall({ op: 'ownText', nodeId: this._nodeId });
    return (res !== null && res !== undefined) ? String(res) : '';
  }

  get tagName() {
    if (this._nodeId === null || this._nodeId === undefined) return '';
    var res = __tdHtmlCall({ op: 'tagName', nodeId: this._nodeId });
    return (res !== null && res !== undefined) ? String(res) : '';
  }

  get parent() {
    if (this._nodeId === null || this._nodeId === undefined) return null;
    var id = __tdHtmlCall({ op: 'parent', nodeId: this._nodeId });
    return (id !== null && id !== undefined && id >= 0) ? new HtmlElement(id) : null;
  }

  get innerHtml() {
    if (this._nodeId === null || this._nodeId === undefined) return '';
    var res = __tdHtmlCall({ op: 'innerHtml', nodeId: this._nodeId });
    return (res !== null && res !== undefined) ? String(res) : '';
  }

  get outerHtml() {
    if (this._nodeId === null || this._nodeId === undefined) return '';
    var res = __tdHtmlCall({ op: 'outerHtml', nodeId: this._nodeId });
    return (res !== null && res !== undefined) ? String(res) : '';
  }

  get attributes() {
    if (this._nodeId === null || this._nodeId === undefined) return {};
    var res = __tdHtmlCall({ op: 'attributes', nodeId: this._nodeId });
    return res || {};
  }

  attr(name) {
    if (this._nodeId === null || this._nodeId === undefined) return null;
    var res = __tdHtmlCall({ op: 'attr', nodeId: this._nodeId, name: String(name) });
    return (res === null || res === undefined) ? null : String(res);
  }

  querySelector(selector) {
    if (this._nodeId === null || this._nodeId === undefined) return null;
    var id = __tdHtmlCall({ op: 'querySelector', nodeId: this._nodeId, selector: String(selector) });
    return (id !== null && id !== undefined && id >= 0) ? new HtmlElement(id) : null;
  }

  querySelectorAll(selector) {
    if (this._nodeId === null || this._nodeId === undefined) return [];
    var ids = __tdHtmlCall({ op: 'querySelectorAll', nodeId: this._nodeId, selector: String(selector) });
    if (!Array.isArray(ids)) return [];
    return ids.map(function(id) { return new HtmlElement(id); });
  }
}

class HtmlDocument {
  constructor(html) {
    this._nodeId = __tdHtmlCall({ op: 'parse', html: String(html || '') });
  }

  static parse(html) {
    return new HtmlDocument(html);
  }

  get text() {
    if (this._nodeId === null || this._nodeId === undefined) return '';
    var res = __tdHtmlCall({ op: 'text', nodeId: this._nodeId });
    return res ? String(res) : '';
  }

  querySelector(selector) {
    if (this._nodeId === null || this._nodeId === undefined) return null;
    var id = __tdHtmlCall({ op: 'querySelector', nodeId: this._nodeId, selector: String(selector) });
    return (id !== null && id !== undefined && id >= 0) ? new HtmlElement(id) : null;
  }

  querySelectorAll(selector) {
    if (this._nodeId === null || this._nodeId === undefined) return [];
    var ids = __tdHtmlCall({ op: 'querySelectorAll', nodeId: this._nodeId, selector: String(selector) });
    if (!Array.isArray(ids)) return [];
    return ids.map(function(id) { return new HtmlElement(id); });
  }

  dispose() {
    if (this._nodeId !== null && this._nodeId !== undefined) {
      __tdHtmlCall({ op: 'dispose', nodeId: this._nodeId });
      this._nodeId = null;
    }
  }
}

var Utils = {
  extractInfoHash: function(magnet) {
    if (!magnet) return '';
    var hexMatch = String(magnet).match(/urn:btih:([0-9a-fA-F]{40})/i);
    if (hexMatch) return hexMatch[1].toLowerCase();
    var b32Match = String(magnet).match(/urn:btih:([A-Za-z2-7]{32})/i);
    if (b32Match) return b32Match[1].toLowerCase();
    return '';
  }
};

class TorrentSource {
  constructor() {
    this.name = '';
    this.key = '';
    this.version = '1.0.0';
    this.description = '';
    this.author = '';
    this.isNsfw = false;
    this.categories = [];
    this.filters = [];
    this.sortings = [];
    this.sortingOrders = [];
    this.customListings = [];
    this.supportsPagination = true;
  }

  static register(sourceInstance) {
    registerSource(sourceInstance);
  }

  async search(query, categoryIndex, filterIndex, sortingIndex, sortingOrderIndex, page) {
    throw new Error('TorrentSource.search() is not implemented');
  }

  async searchCustom(listingIndex, page) {
    throw new Error('Custom listings are not supported by this source.');
  }
}

function registerSource(sourceOrClass) {
  if (!sourceOrClass) return;
  if (typeof sourceOrClass === 'function') {
    __tdRegisteredSource = new sourceOrClass();
  } else {
    __tdRegisteredSource = sourceOrClass;
  }
}

function __tdResolveSourceInstance() {
  if (__tdRegisteredSource) return __tdRegisteredSource;
  if (typeof source !== 'undefined' && source) {
    __tdRegisteredSource = typeof source === 'function' ? new source() : source;
    return __tdRegisteredSource;
  }
  if (module && module.exports) {
    var exp = module.exports.default || module.exports;
    if (typeof exp === 'function') {
      __tdRegisteredSource = new exp();
      return __tdRegisteredSource;
    }
    if (typeof exp === 'object' && exp !== null && typeof exp.search === 'function') {
      __tdRegisteredSource = exp;
      return __tdRegisteredSource;
    }
  }
  return null;
}

function __tdGetSourceMetadata() {
  var src = __tdResolveSourceInstance();
  if (!src) {
    throw new Error('No TorrentSource registered. Call registerSource(new YourSource()) at the bottom of your script.');
  }
  var cats = Array.isArray(src.categories) ? src.categories.map(String) : [];
  var filts = Array.isArray(src.filters) ? src.filters.map(String) : [];
  var sorts = Array.isArray(src.sortings) ? src.sortings.map(String) : [];
  var orders = Array.isArray(src.sortingOrders) ? src.sortingOrders.map(String) : [];
  var customs = Array.isArray(src.customListings) ? src.customListings.map(String) : [];

  return JSON.stringify({
    name: String(src.name || '').trim(),
    key: String(src.key || src.name || '').trim(),
    version: String(src.version || '1.0.0').trim(),
    description: src.description ? String(src.description) : '',
    author: src.author ? String(src.author) : '',
    isNsfw: Boolean(src.isNsfw),
    categories: cats,
    filters: filts,
    sortings: sorts,
    sortingOrders: orders,
    customListings: customs,
    supportsPagination: src.supportsPagination !== false
  });
}

function __tdRunPromiseTask(taskId, invokeFn, missingMsg) {
  try {
    var src = __tdResolveSourceInstance();
    if (!src) {
      sendMessage('td_search_result', JSON.stringify({
        taskId: taskId,
        ok: false,
        error: missingMsg
      }));
      return;
    }
    Promise.resolve(invokeFn(src)).then(function(result) {
      sendMessage('td_search_result', JSON.stringify({
        taskId: taskId,
        ok: true,
        data: result || { torrents: [] }
      }));
    }).catch(function(err) {
      sendMessage('td_search_result', JSON.stringify({
        taskId: taskId,
        ok: false,
        error: err && err.message ? String(err.message) : String(err)
      }));
    });
  } catch (err) {
    sendMessage('td_search_result', JSON.stringify({
      taskId: taskId,
      ok: false,
      error: err && err.message ? String(err.message) : String(err)
    }));
  }
}

function __tdRunSearch(taskId, query, categoryIndex, filterIndex, sortingIndex, sortingOrderIndex, page) {
  __tdRunPromiseTask(
    taskId,
    function(src) {
      if (typeof src.search !== 'function') {
        throw new Error('TorrentSource instance or search() method not found');
      }
      return src.search(query, categoryIndex, filterIndex, sortingIndex, sortingOrderIndex, page);
    },
    'TorrentSource instance or search() method not found'
  );
}

function __tdRunCustomSearch(taskId, listingIndex, page) {
  __tdRunPromiseTask(
    taskId,
    function(src) {
      if (typeof src.searchCustom !== 'function') {
        throw new Error('Custom listings are not supported by this source.');
      }
      return src.searchCustom(listingIndex, page);
    },
    'TorrentSource instance or searchCustom() method not found'
  );
}
''';

/// Sample JS extension template shown in the Extensions UI.
const String kJsExtensionSampleTemplate = r'''
// Torrents Digger External JS Extension Template
class ExampleTorrentSource extends TorrentSource {
  name = "Example Source";
  key = "example_source";
  version = "1.0.0";
  description = "Sample external JS scraper using Network & HtmlDocument";
  author = "Community";
  isNsfw = false;

  // Leave an array empty if the source doesn't have that dropdown
  categories = ["All", "Movies", "TV", "Anime", "Software"];
  filters = [];
  sortings = ["Seeders", "Newest"];
  sortingOrders = [];
  supportsPagination = true;

  async search(query, categoryIndex, filterIndex, sortingIndex, sortingOrderIndex, page) {
    const currentPage = page || 1;
    const url = `https://example.com/search?q=${encodeURIComponent(query)}&page=${currentPage}`;

    // Network.get automatically uses Torrents Digger's Proxy, Custom DNS & Cloudflare cookies
    const res = await Network.get(url);
    const doc = HtmlDocument.parse(res.body);

    const torrents = doc.querySelectorAll("table.torrents tbody tr").map(row => {
      const titleEl = row.querySelector("td.name a");
      const magnetEl = row.querySelector("a[href^='magnet:']");
      const magnet = magnetEl ? (magnetEl.attr("href") || "") : "";

      return {
        name: titleEl ? titleEl.text.trim() : "Unknown",
        magnet: magnet,
        infoHash: Utils.extractInfoHash(magnet),
        size: row.querySelector("td.size")?.text.trim() || "0 B",
        date: row.querySelector("td.date")?.text.trim() || "",
        seeders: row.querySelector("td.seeds")?.text.trim() || "0",
        leechers: row.querySelector("td.leeches")?.text.trim() || "0",
        totalDownloads: "0",
        sourceUrl: titleEl ? titleEl.attr("href") : null,
      };
    });

    doc.dispose();

    return {
      torrents: torrents,
      previousPage: currentPage > 1 ? currentPage - 1 : null,
      currentPage: currentPage,
      nextPage: torrents.length > 0 ? currentPage + 1 : null,
    };
  }
}

registerSource(new ExampleTorrentSource());
''';

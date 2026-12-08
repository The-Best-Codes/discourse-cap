/* eslint-disable ember/no-jquery */

const VISIBLE_WIDGET_SELECTOR = "cap-widget.discourse-cap-widget";
const MAX_SOLVES_PER_REQUEST = 2;
const SOLVE_TIMEOUT_MS = 120_000;

let hiddenWidget;
let widgetScriptPromise;
let tokenQueue = Promise.resolve();

function shareCspNonceWithCap() {
  const nonce = document.querySelector("script[nonce]")?.nonce;
  if (nonce && !window.CAP_SCRIPT_NONCE) {
    window.CAP_SCRIPT_NONCE = nonce;
  }
}

export function loadCapWidget(scriptUrl, loadScript) {
  if (window.Cap) {
    return Promise.resolve();
  }
  shareCspNonceWithCap();
  widgetScriptPromise ||= Promise.resolve(loadScript(scriptUrl)).catch(
    (error) => {
      widgetScriptPromise = null;
      throw error;
    },
  );
  return widgetScriptPromise;
}

function solve(widget) {
  return new Promise((resolve, reject) => {
    const cleanUp = () => {
      clearTimeout(timeout);
      widget.removeEventListener("solve", onSolve);
      widget.removeEventListener("error", onError);
    };
    const onSolve = (event) => {
      cleanUp();
      resolve(event.detail.token);
    };
    const onError = (event) => {
      cleanUp();
      reject(event.detail);
    };
    const timeout = setTimeout(
      () => onError({ detail: new Error("Cap solve timed out") }),
      SOLVE_TIMEOUT_MS,
    );

    widget.addEventListener("solve", onSolve);
    widget.addEventListener("error", onError);
    // solve() returns undefined when a solve is already running; the event still fires.
    Promise.resolve(widget.solve())
      .then((result) => result?.token && onSolve({ detail: result }))
      .catch((error) => onError({ detail: error }));
  });
}

function findOrCreateWidget(endpoint) {
  const visibleWidget = document.querySelector(VISIBLE_WIDGET_SELECTOR);
  if (visibleWidget) {
    return visibleWidget;
  }
  hiddenWidget ||= new window.Cap({ apiEndpoint: endpoint }).widget;
  return hiddenWidget;
}

async function takeSingleUseToken(settings, loadScript, { discardExisting }) {
  await loadCapWidget(settings.cap_widget_script_url, loadScript);
  const widget = findOrCreateWidget(settings.cap_endpoint);

  if (discardExisting) {
    widget.reset();
  }
  const token = widget.token || (await solve(widget));
  widget.reset();
  return token;
}

// Queued so parallel requests never receive the same single-use token.
export function getCapToken(settings, loadScript, options = {}) {
  const token = tokenQueue.then(() =>
    takeSingleUseToken(settings, loadScript, options),
  );
  tokenQueue = token.catch(() => {});
  return token;
}

function isSameOriginWrite(request) {
  const method = (request.type || request.method || "GET").toUpperCase();
  if (method === "GET" || method === "HEAD") {
    return false;
  }
  try {
    const url = new URL(request.url || location.href, location.href);
    return url.origin === location.origin;
  } catch {
    return false;
  }
}

export function installCapAjax($, settings, loadScript) {
  if ($.ajax.installedByDiscourseCap) {
    return;
  }
  const originalAjax = $.ajax;

  // Resends a request with a Cap token when the server answers X-Cap-Required.
  function ajaxWithCap(urlOrOptions, maybeOptions) {
    const request =
      typeof urlOrOptions === "object"
        ? { ...urlOrOptions }
        : { ...maybeOptions, url: urlOrOptions };

    if (!isSameOriginWrite(request)) {
      return originalAjax.call($, request);
    }

    const { success, error, complete } = request;
    delete request.success;
    delete request.error;
    delete request.complete;

    const result = $.Deferred();
    const context = request.context || request;
    let currentXhr;
    let solves = 0;

    const settle = (succeeded, args) => {
      if (succeeded) {
        success?.apply(context, args);
        result.resolveWith(context, args);
      } else {
        error?.apply(context, args);
        result.rejectWith(context, args);
      }
      const xhr = succeeded ? args[2] : args[0];
      complete?.call(context, xhr, args[1]);
    };

    const retryWithCapOrSettle = (xhr, settleThis) => {
      const capRequired = xhr?.getResponseHeader?.("X-Cap-Required");
      if (!capRequired || solves >= MAX_SOLVES_PER_REQUEST) {
        return settleThis();
      }
      solves++;
      getCapToken(settings, loadScript, { discardExisting: solves > 1 }).then(
        send,
        (solveError) => {
          // eslint-disable-next-line no-console
          console.warn("[discourse-cap] could not solve Cap:", solveError);
          settleThis();
        },
      );
    };

    const send = (capToken) => {
      const headers = { ...request.headers };
      if (capToken) {
        headers["X-Cap-Token"] = capToken;
      }
      currentXhr = originalAjax.call($, { ...request, headers });
      currentXhr.then(
        (data, status, xhr) =>
          retryWithCapOrSettle(xhr, () => settle(true, [data, status, xhr])),
        (xhr, status, thrown) =>
          retryWithCapOrSettle(xhr, () => settle(false, [xhr, status, thrown])),
      );
    };

    send(null);

    const promise = result.promise();
    promise.abort = (...args) => currentXhr?.abort(...args);
    return promise;
  }

  ajaxWithCap.installedByDiscourseCap = true;
  $.ajax = ajaxWithCap;
}

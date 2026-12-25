/**
 * Copyright 2026 BitWise Media Group Ltd
 * SPDX-License-Identifier: MIT
 */

/* auto-dj docs: the landing's command rows (overrides/home.html).
 *
 * Runs on every page load through Material's document$ (instant navigation swaps
 * the page without reloading scripts), tearing down the previous page's observers first.
 *
 * Command rows (.ad-cmd code) are split into shell words so they wrap only between
 * arguments; the last word on each wrapped line gets data-wrap, and extra.css appends
 * the shell's " \" continuation. The copy button copies the one-line command.
 */
(function () {
  "use strict";

  var cleanups = [];

  // A command's shell words, quoted arguments kept whole.
  function words(cmd) {
    return cmd.match(/(?:"[^"]*"|'[^']*'|\S)+/g) || [];
  }

  function wrapCommand(code) {
    if (!code.dataset.cmd) {
      var cmd = code.textContent.trim();
      code.dataset.cmd = cmd;
      code.textContent = "";
      words(cmd).forEach(function (w) {
        var span = document.createElement("span");
        span.className = "ad-arg";
        span.textContent = w;
        code.appendChild(span);
      });
    }
    var mark = function () {
      var spans = code.children;
      for (var i = 0; i < spans.length; i++) {
        var next = spans[i + 1];
        spans[i].toggleAttribute("data-wrap", !!next && next.offsetTop > spans[i].offsetTop);
      }
    };
    mark();
    if (document.fonts) document.fonts.ready.then(mark);
    var ro = new ResizeObserver(mark);
    ro.observe(code);
    cleanups.push(function () {
      ro.disconnect();
    });
  }

  function setup() {
    cleanups.forEach(function (fn) {
      fn();
    });
    cleanups = [];
    document.querySelectorAll(".ad-cmd code").forEach(wrapCommand);
  }

  // Copy buttons on the command rows. Delegated once on document, so it survives
  // instant navigation; scoped to .ad-cmd so it never touches Material's own code-block
  // buttons. Reuses Material's snackbar so the feedback matches the native button.
  document.addEventListener("click", function (e) {
    var btn = e.target.closest(".ad-cmd .md-code__button");
    if (!btn) return;
    var code = btn.closest(".ad-cmd").querySelector("code");
    if (!code) return;
    navigator.clipboard.writeText(code.dataset.cmd || code.textContent.trim()).then(function () {
      btn.focus();
      var dialog = document.querySelector("[data-md-component=dialog]");
      if (!dialog) return;
      (dialog.querySelector(".md-dialog__inner") || dialog).textContent = "Copied to clipboard";
      dialog.classList.add("md-dialog--active");
      clearTimeout(dialog.adResetTimer);
      dialog.adResetTimer = setTimeout(function () {
        dialog.classList.remove("md-dialog--active");
      }, 2000);
    });
  });

  if (window.document$) window.document$.subscribe(setup);
  else document.addEventListener("DOMContentLoaded", setup);
})();

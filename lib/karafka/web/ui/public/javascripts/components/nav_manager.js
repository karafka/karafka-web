/*
  Collapses the navigation to its icons (wide screens only) and remembers it across page loads.

  The state is a class on <html>, which Turbo visits keep and which is set before the first paint,
  so a collapsed navigation never shows up whole first. Hovering the collapsed navigation shows it
  whole again (see navigation.css).

  It also keeps the scroll position of the navigation: a Turbo visit replaces the body, so without it
  the navigation would jump back to the top on each click.

  The folded groups are kept in a cookie, so the server renders them folded (see nav_group helper).
*/

class NavManager {
  // Same key and values as in Web UI 1.0 and older ('false' means collapsed), so a stored choice
  // keeps working
  static STORAGE_KEY = 'drawer-side_visibility';
  static SCROLL_KEY = 'drawer-side_scroll';
  static FOLDED_COOKIE = 'karafka_nav_folded';

  static applyStoredState() {
    let stored = null;

    try {
      stored = localStorage.getItem(NavManager.STORAGE_KEY);
    } catch (_) {
      // Storage may be unavailable (privacy settings), then the navigation starts expanded
    }

    document.documentElement.classList.toggle('nav-collapsed', stored === 'false');
  }

  static toggle() {
    const root = document.documentElement;
    const nav = document.getElementById('drawer-side');
    const collapsed = root.classList.toggle('nav-collapsed');

    // Right after the click the pointer is still over the navigation, so without this the hover
    // would keep it whole until the pointer leaves. A keyboard click has no pointer to leave, so it
    // must not set it.
    root.classList.toggle('nav-collapsed-now', collapsed && nav.matches(':hover'));

    try {
      localStorage.setItem(NavManager.STORAGE_KEY, String(!collapsed));
    } catch (_) {
      // Without storage it still collapses, it is just not remembered
    }
  }

  static allowPeek() {
    document.documentElement.classList.remove('nav-collapsed-now');
  }

  static saveFolded() {
    const folded = Array.from(document.querySelectorAll('[data-nav-group]:not([open])'))
      .map((group) => group.dataset.navGroup)
      .join(',');

    document.cookie = `${NavManager.FOLDED_COOKIE}=${encodeURIComponent(folded)}; path=/; max-age=31536000; samesite=lax`;
  }

  static saveScroll() {
    const nav = document.getElementById('drawer-side');

    if (!nav) { return }

    try {
      sessionStorage.setItem(NavManager.SCROLL_KEY, String(nav.scrollTop));
    } catch (_) {
      // Without storage the navigation starts from the top on each page
    }
  }

  static restoreScroll() {
    const nav = document.getElementById('drawer-side');

    if (!nav) { return }

    try {
      nav.scrollTop = Number(sessionStorage.getItem(NavManager.SCROLL_KEY));
    } catch (_) {
      // Same as above
    }
  }

  // Bound once to the page changes only and not in the constructor, as live polling runs that on
  // the page being viewed, where restoring would undo any scrolling done since the page was opened
  static bindScroll() {
    document.addEventListener('turbo:before-render', NavManager.saveScroll);
    document.addEventListener('turbo:render', NavManager.restoreScroll);
    window.addEventListener('pagehide', NavManager.saveScroll);
    document.addEventListener('DOMContentLoaded', NavManager.restoreScroll);
  }

  // Runs on each Turbo load. Adding the same static handlers again to an element is a no-op.
  constructor() {
    const button = document.querySelector('.btn-toggle-nav-collapsed');

    // Error pages have no navigation
    if (!button) { return }

    button.addEventListener('click', NavManager.toggle);
    document.getElementById('drawer-side').addEventListener('mouseleave', NavManager.allowPeek);
    document.querySelectorAll('[data-nav-group]').forEach((group) => {
      group.addEventListener('toggle', NavManager.saveFolded);
    });
  }
}

// This script loads synchronously in <head>, so this runs before the body is rendered
NavManager.applyStoredState();
NavManager.bindScroll();

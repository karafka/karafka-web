class TabsManager {
  constructor() {
    this.storageKey = 'karafkaActiveTabsv2';
  }

  // Reads the active tabs from local storage
  readAllActiveTabs() {
    const rawActiveTabs = localStorage.getItem(this.storageKey);
    return rawActiveTabs ? JSON.parse(rawActiveTabs) : {};
  }

  // Saves the active tabs to local storage
  saveAllActiveTabs(data) {
    localStorage.setItem(this.storageKey, JSON.stringify(data));
  }

  // Saves the current state of active tabs
  saveCurrentActiveTabs() {
    const activeTabs = document.querySelectorAll('.inline-tabs > .active');
    const url = window.location.href.split('?')[0];
    let currentActiveTabs = [];
    let allTabs = this.readAllActiveTabs();

    activeTabs.forEach(activeTab => {
      currentActiveTabs.push(activeTab.id);
    });

    allTabs[url] = currentActiveTabs;
    this.saveAllActiveTabs(allTabs);
  }

  // Sets the active tabs based on stored data
  setActiveTabs() {
    const url = window.location.href.split('?')[0];
    const allTabs = this.readAllActiveTabs();
    const storedTabs = allTabs[url] || [];

    // Each group of tabs shows its stored tab, or its default one when none of its tabs is stored
    // (first visit or a group that was not there back then)
    const activeTabs = Array.from(document.querySelectorAll('.inline-tabs')).map(group => {
      const tabs = Array.from(group.querySelectorAll('.custom-tab'));
      const tab = tabs.find(tab => storedTabs.includes(tab.id) && !tab.disabled) ||
        tabs.find(tab => tab.classList.contains('active'));

      return tab?.id;
    }).filter(Boolean);

    activeTabs.forEach(activeTabId => {
      const tabElement = document.getElementById(activeTabId);

      if (tabElement && !tabElement.disabled) {
        const parent = tabElement.parentElement;

        // Remove 'active' class from all sibling elements
        parent.querySelectorAll('.custom-tab').forEach(function(sibling) {
          sibling.classList.remove('active');
        });

        tabElement.classList.add('active')
        var content = document.getElementById(tabElement.getAttribute('data-target'))
        if (content) {
          content.classList.remove('hidden')
        }
      }
    });
  }

  // Initializes tab management and event listeners
  manageTabs() {
    this.setActiveTabs();
    var self = this;

    document.querySelectorAll('.inline-tabs > .custom-tab').forEach(function(button) {
      button.addEventListener('click', function(event) {
        const parent = this.parentElement;

        // Remove 'active' class from all sibling elements
        parent.querySelectorAll('.custom-tab').forEach(function(sibling) {
          sibling.classList.remove('active');
          var target = sibling.getAttribute('data-target')
          var content = document.getElementById(target)
          if (content) {
            content.classList.add('hidden')
          }
        });

        this.classList.add('active');
        self.saveCurrentActiveTabs();
        self.setActiveTabs()
      });
    });
  }
}

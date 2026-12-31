// Remembers which lines of the charts are hidden. They are stored by name and not by position, as
// the topics on a chart and their order change over time.
class DatasetStateManager {
  constructor() {
    this.storageKey = 'karafkaDisabledDatasets';
  }

  // Reads all disabled datasets from localStorage
  readAll() {
    const raw = localStorage.getItem(this.storageKey);
    return raw ? JSON.parse(raw) : {};
  }

  // Saves all disabled datasets to localStorage
  saveAll(data) {
    localStorage.setItem(this.storageKey, JSON.stringify(data));
  }

  // Saves the current disabled datasets for all '.chartjs-line' charts
  saveCurrent() {
    const charts = document.querySelectorAll('.chartjs');
    const url = window.location.href.split('?')[0];
    let currentDisabled = {};
    let allDisabled = this.readAll();

    charts.forEach(chart => {
      const chartId = chart.id;
      const chartInstance = Chart.getChart(chartId);
      if (!chartInstance || !chartInstance.legend || !chartInstance.legend.legendItems) return;

      const items = chartInstance.legend.legendItems;
      const names = items.map(item => item.text);

      // Keep the hidden ones that are not on the chart right now, they may come back. Older versions
      // stored positions, which are of no use here.
      const absent = this.getCurrentChart(chartId)
        .filter(name => typeof name === 'string' && !names.includes(name));
      const disabled = items.filter(item => item.hidden).map(item => item.text).concat(absent);

      if (disabled.length > 0) {
        currentDisabled[chartId] = disabled;
      }
    });

    allDisabled[url] = currentDisabled;
    this.saveAll(allDisabled);
  }

  // Retrieves the names of the disabled datasets for a specific chart ID
  getCurrentChart(chartId) {
    const url = window.location.href.split('?')[0];
    let allDisabled = this.readAll();
    let currentDisabled = allDisabled[url] || {};
    return currentDisabled[chartId] || [];
  }
}

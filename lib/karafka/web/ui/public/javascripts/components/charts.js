// Charts are drawn on a canvas, which does not follow the theme on its own. Functions are resolved on
// each chart update, while Chart.js copies plain values into a chart when creating it.
function themeColor(name) {
  return () => getComputedStyle(document.documentElement).getPropertyValue(name);
}

Chart.defaults.scale.ticks.color = themeColor('--color-base-content');
Chart.defaults.scale.grid.color = themeColor('--color-base-300');
Chart.defaults.scale.border.color = themeColor('--color-base-300');
Chart.defaults.plugins.legend.labels.color = themeColor('--color-base-content');

function refreshCharts(newDoc) {
  const lineChartsManager = new LineChartsManager();
  lineChartsManager.refreshAndRender(newDoc, true);

  const barChartManager = new BarChartManager();
  barChartManager.refreshAndRenderBarCharts(newDoc, true);
}

// Turbo visits and live poll refreshes replace the page content without destroying its charts.
// Chart.js keeps each chart registered (with its listeners) until destroyed, which would keep the
// elements of every page with charts alive, so we destroy those whose canvas is gone.
function destroyDetachedCharts() {
  Object.values(Chart.instances).forEach((chart) => {
    if (!chart.canvas || !chart.canvas.isConnected) {
      chart.destroy();
    }
  });
}

function manageCharts() {
  destroyDetachedCharts();

  const lineChartsManager = new LineChartsManager();
  lineChartsManager.refreshAndRender(document, false);

  const barChartManager = new BarChartManager();
  barChartManager.refreshAndRenderBarCharts(document, false);
}

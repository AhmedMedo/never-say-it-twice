// Helpers for the browser pages.
function formatMoney(amount, currency = "EUR") {
  return new Intl.NumberFormat("en", { style: "currency", currency }).format(amount);
}

module.exports = { formatMoney };

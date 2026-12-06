// Invoices live in memory: this is a small demo shop.
const invoices = [];

function createInvoice(customer, lines) {
  const total = lines.reduce((sum, line) => sum + line.price * line.quantity, 0);
  const invoice = { id: invoices.length + 1, customer, lines, total, createdAt: new Date().toISOString() };
  invoices.push(invoice);
  return invoice;
}

function findInvoice(id) {
  return invoices.find((invoice) => invoice.id === id) || null;
}

function listInvoices() {
  return invoices.slice();
}

module.exports = { createInvoice, findInvoice, listInvoices };

const test = require("node:test");
const assert = require("node:assert");
const { createInvoice } = require("../api/invoices");

test("an invoice total adds up its lines", () => {
  const invoice = createInvoice("Acme", [
    { price: 10, quantity: 2 },
    { price: 5, quantity: 1 },
  ]);
  assert.strictEqual(invoice.total, 25);
});

// Generated from the API schema by the build. Do not edit by hand.
const BASE_URL = "http://localhost:3000";

async function getInvoice(id) {
  const res = await fetch(`${BASE_URL}/invoices/${id}`);
  return res.json();
}

module.exports = { BASE_URL, getInvoice };

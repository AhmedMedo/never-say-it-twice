const http = require("node:http");
const { createInvoice, findInvoice, listInvoices } = require("./invoices");

function send(res, status, body) {
  res.writeHead(status, { "content-type": "application/json" });
  res.end(JSON.stringify(body));
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, "http://localhost");

  if (req.method === "GET" && url.pathname === "/invoices") {
    return send(res, 200, listInvoices());
  }

  const match = url.pathname.match(/^\/invoices\/(\d+)$/);
  if (req.method === "GET" && match) {
    const invoice = findInvoice(Number(match[1]));
    return invoice ? send(res, 200, invoice) : send(res, 404, { message: "invoice not found" });
  }

  if (req.method === "POST" && url.pathname === "/invoices") {
    let raw = "";
    req.on("data", (chunk) => (raw += chunk));
    req.on("end", () => {
      try {
        const { customer, lines } = JSON.parse(raw);
        send(res, 201, createInvoice(customer, lines));
      } catch {
        send(res, 400, { message: "bad invoice" });
      }
    });
    return;
  }

  send(res, 404, { message: "not found" });
});

if (require.main === module) server.listen(process.env.PORT || 3000);

module.exports = server;

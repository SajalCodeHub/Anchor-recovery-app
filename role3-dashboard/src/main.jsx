import React from "react";
import { createRoot } from "react-dom/client";
import Dashboard from "./Dashboard.jsx";

document.body.style.margin = "0";
document.body.style.background = "#f1f5f2";

createRoot(document.getElementById("root")).render(
  <React.StrictMode>
    <Dashboard />
  </React.StrictMode>
);

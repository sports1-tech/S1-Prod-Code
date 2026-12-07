import assert from "node:assert/strict";
import test from "node:test";
import { askTodoBuild, clean, todoBuildSlot } from "./desk.mjs";

const item = (id, stage, extra = {}) => ({
  id,
  name: id,
  type: "feature",
  priority: "p2",
  stage,
  ...extra,
});

test("morning slot is before noon IST and evening is after", () => {
  assert.equal(todoBuildSlot(Date.parse("2026-11-02T07:00:00+05:30")).slot, "morning");
  assert.equal(todoBuildSlot(Date.parse("2026-11-02T17:00:00+05:30")).slot, "evening");
  assert.equal(todoBuildSlot(Date.parse("2026-11-02T17:00:00+05:30")).key, "productcheck:2026-11-02:evening");
});

test("asks only for To do items and keeps an existing Yes", () => {
  const desk = {
    product: [
      item("backlog"),
      item("todo-new", "todo"),
      item("todo-later", "todo", { buildAsk: "later" }),
      item("todo-yes", "todo", { buildAsk: "yes", buildYesAt: 5 }),
      item("doing", "doing"),
    ],
  };
  const result = askTodoBuild(desk, Date.parse("2026-11-02T07:00:00+05:30"));
  assert.equal(result.waiting, 2);
  assert.equal(desk.product[1].buildAsk, "waiting");
  assert.equal(desk.product[2].buildAsk, "waiting");
  assert.equal(desk.product[3].buildAsk, "yes");
  assert.equal(desk.product[4].buildAsk, undefined);
  const saved = clean({ product: desk.product });
  assert.equal(saved.product.find((row) => row.id === "todo-yes").buildAsk, "yes");
  assert.equal(saved.product.find((row) => row.id === "todo-yes").buildYesAt, 5);
});

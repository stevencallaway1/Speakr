import { defineConfig } from "vitest/config";

export default defineConfig({
  define: { __TEST_HOOKS__: "true" },
  test: {
    include: ["tests/unit/**/*.test.ts"],
    environment: "node",
  },
});

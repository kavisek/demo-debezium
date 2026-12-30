import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Writes a self-contained server, which keeps the image small.
  output: "standalone",
};

export default nextConfig;

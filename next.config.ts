import { withSentryConfig } from "@sentry/nextjs/config";
import type { NextConfig } from "next";

import { buildSecurityHeaders } from "./lib/security-headers";

// Vercel Functions run on Linux x64 without a GPU. onnxruntime-node ships
// binaries for every platform and downloads the CUDA and TensorRT providers on
// Linux x64, so including the whole package made each deployment store about
// 700 MB of functions. Only its JavaScript and the Linux x64 CPU build are
// shipped (#201).
const onnxRuntimeFiles = [
  "./node_modules/onnxruntime-node/package.json",
  "./node_modules/onnxruntime-node/dist/**/*",
  "./node_modules/onnxruntime-node/bin/*/linux/x64/libonnxruntime.so*",
  "./node_modules/onnxruntime-node/bin/*/linux/x64/onnxruntime_binding.node",
  "./node_modules/onnxruntime-common/**/*",
];

const nextConfig: NextConfig = {
  allowedDevOrigins: ["127.0.0.1"],
  poweredByHeader: false,
  async headers() {
    return [{ source: "/:path*", headers: buildSecurityHeaders(process.env) }];
  },
  serverExternalPackages: ["@huggingface/transformers", "onnxruntime-node", "onnxruntime-common"],
  outputFileTracingIncludes: {
    "/api/match/compare": [
      "./ml/models/scratch-v3/encoder.onnx",
      "./ml/models/scratch-v3/tokenizer.json",
      ...onnxRuntimeFiles,
    ],
    "/api/embed": onnxRuntimeFiles,
  },
  // OAuth codes must not appear in development request logs.
  logging: { incomingRequests: { ignore: [/^\/auth\/callback(?:[/?]|$)/] } },
};

// Source maps are uploaded only where the Vercel integration provides
// SENTRY_AUTH_TOKEN, SENTRY_ORG and SENTRY_PROJECT. Local and CI builds skip it.
export default withSentryConfig(nextConfig, {
  silent: !process.env.SENTRY_AUTH_TOKEN,
  telemetry: false,
});

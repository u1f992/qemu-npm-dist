import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));

/** Absolute path to the qemu-system-x86_64.exe binary */
export const qemuSystem = join(__dirname, "bin", "qemu-system-x86_64.exe");

/** Absolute path to the qemu-img.exe binary */
export const qemuImg = join(__dirname, "bin", "qemu-img.exe");

/** Absolute path to the share/qemu directory (firmware files) */
export const shareDir = join(__dirname, "share", "qemu");

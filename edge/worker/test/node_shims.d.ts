// Tests run under Node (vitest). Declares only the Node APIs the tests use,
// so @types/node does not leak its globals into the Workers typecheck.
interface ImportMeta {
  readonly url: string;
}

declare module 'node:fs' {
  export function readFileSync(path: URL, encoding: 'utf8'): string;
}

declare module 'node:crypto' {
  interface TestHmac {
    update(value: string): TestHmac;
    digest(): Uint8Array;
    digest(encoding: 'hex'): string;
  }

  export function createHmac(algorithm: string, key: string): TestHmac;
}

declare module 'node:vm' {
  export function runInNewContext(source: string, context: object): unknown;
}

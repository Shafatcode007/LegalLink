// Tests run under Node (vitest). Declares only the Node APIs the tests use,
// so @types/node does not leak its globals into the Workers typecheck.
interface ImportMeta {
  readonly url: string;
}

declare module 'node:fs' {
  export function readFileSync(path: URL, encoding: 'utf8'): string;
}

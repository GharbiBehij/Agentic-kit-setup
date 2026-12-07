// .dependency-cruiser.cjs — executable mirror of docs/architecture/snapshot.md §3.
// Every row of the "allowed dependencies" table should have a rule here. Paths are EXAMPLES: adapt them.
/** @type {import('dependency-cruiser').IConfiguration} */
module.exports = {
  forbidden: [
    {
      name: 'no-circular',
      severity: 'error',
      from: {},
      to: { circular: true },
    },
    {
      name: 'contracts-is-a-leaf',
      comment: 'The source of truth depends on nothing in the app.',
      severity: 'error',
      from: { path: '^packages/contracts' },
      to: { path: '^(apps|src|packages/(?!contracts))' },
    },
    {
      name: 'no-cross-app-imports',
      comment: 'Apps talk through contracts/APIs, never by importing each other.',
      severity: 'error',
      from: { path: '^apps/([^/]+)/' },
      to: { path: '^apps/', pathNot: '^apps/$1/' },
    },
    {
      name: 'state-has-a-single-writer',
      comment: 'Only the state manager may import the state repository.',
      severity: 'error',
      from: { pathNot: '(state-manager|state\\.repository)' },
      to: { path: 'state\\.repository' },
    },
  ],
  options: {
    doNotFollow: { path: 'node_modules' },
    tsConfig: { fileName: 'tsconfig.json' },
  },
};

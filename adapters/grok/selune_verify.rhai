// Selûne verification workflow for xAI Grok CLI (`/workflow selune_verify`)
// Filename MUST match `meta.name` ("selune_verify") for Grok workflow discovery.

const meta = #{
    name: "selune_verify",
    description: "Run read-only Selûne verification gates (doctor, MoonBit tests, pure-MoonBit MARS self-test, Warden gate, unified hygiene, and wiki lint) with strict 10-value evidence reporting.",
    version: "1.1.0",
};

fn build_verify_prompt(target) {
    let scope = if target == "" { "all" } else { target };
    `Run the Selûne read-only verification gate (scope: ${scope}).

Execute these read-only checks from the repository root and do NOT modify any files:
1. ./bin/selune doctor --json
2. ./bin/selune test` + (if scope == "all" { "" } else { ` ${scope}` }) + `
3. ./bin/selune mars self-test
4. ./bin/selune warden gate
5. ./bin/selune hygiene
6. If llm-wiki/ exists: ./bin/selune wiki lint

Check git status to confirm held_out_tests/ and obligations.mars have no unauthorized edits.
Report results strictly using the 10-value evidence vocabulary (proved, passed, failed, disproved, counterexample, timeout, unknown, unsupported, cancelled, tool-error). Never upgrade timeout/unknown/unsupported/cancelled to passed.`
}

fn run(args) {
    let target = if args != () && "target" in args { args.target } else { "" };
    let prompt = build_verify_prompt(target);

    let report = agent(#{
        role: "selune-auditor",
        prompt: prompt,
        read_only: true,
    });

    #{
        workflow: meta.name,
        scope: if target == "" { "all" } else { target },
        report: report,
    }
}

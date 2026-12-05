# Telemetry Indicators (`devflow.metrics` Step 3)

1. **Context Reduction %**: >50% indicates `post-bash-output-filter.sh` suppresses terminal noise effectively.
2. **Cache Read Ratio**: >40% indicates prompt cache reuse across consecutive turns.
3. **Tool Success Rate**: >90% indicates clean tool execution (alias `pass_at_1_rate` kept in JSON).
4. **Retry Loops**: non-zero counts highlight friction in test or build commands.
5. **Context per turn / compactions**: commands approaching window limits or frequent auto-compactions are candidates for on-demand references or subagent fan-out.
6. **Injected by hooks**: fixed per-turn token overhead added before any work starts.
7. **Tool output tokens / error %**: tools flooding context or failing often point to missing filters or unclear skill instructions.
8. **Command p90 duration**: long tails show where the pipeline stalls.
9. **Feature Completion Rate %**: <70% indicates pipeline drop-off before ship/PR.
10. **Plan vs Touched Ratio**: large mismatch highlights scope creep or planning blind spots.

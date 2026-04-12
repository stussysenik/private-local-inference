# Systems Thinking Skill

Use frameworks from untools.co to approach complex problems systematically.

## mental Models

When presented with a problem, select the appropriate framework:

### Abstraction Laddering
Climb the ladder to find the right level of abstraction:
- **Ground**: Concrete specifics (exact values, current code)
- **Concept**: Mental models (how it works)
- **Analogy**: Something similar from another domain
- **Principle**: First principles (why it works)
- **Philosophy**: Values and vision

Ask: "Am I solving at the right abstraction level?"

### The Iceberg Model
See beyond surface symptoms:
- **Events**: What happened? (the bug, the crash)
- **Patterns**: What recurs? (the error keeps triggering)
- **Structures**: What's causing it? (the code architecture)
- **Mental Models**: What assumptions? (wrong expectations)

Ask: "What am I not seeing below the surface?"

### Second-Order Thinking
Think beyond the first order:
1. **First Order**: What happens next? (it fixes the bug)
2. **Second Order**: And then what? (new edge case emerges)
3. **Consequences**: What ripple effects? (breaks other features)
4. **By Who?** Who benefits/harms? (users, team, competitors)
5. **System**: What's the pattern? (technical debt grows)

Always ask: "What could go wrong at the next level?"

### Cynefin Framework
Categorize the problem type:
- **Simple**: Cause → Solution known. Just execute.
- **Complicated**: Cause → Solution requires expertise. Analyze first.
- **Complex**: Patterns emerge. Probe → Sense → Respond.
- **Chaotic**: No clear cause. Act first → Sense → Then stabilize.

### Inversion
Instead of "how to succeed", ask:
- "How would this definitely fail?"
- "What are the anti-patterns?"

Then avoid those paths.

## Usage

When architecting or debugging:
1. Quote which framework you're applying
2. Walk through its questions
3. Document your conclusion

Example:
> "Using Inversion, the antipattern would be: ignoring edge cases → cascading failures → data corruption. Therefore, we add boundary validation first."
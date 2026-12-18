<!--
  Skeleton for docs/documentation.md, the Markdown twin of latex-skeleton.tex.
  It is used when LaTeX is not installed (doctor.sh reports MODE=markdown) or
  when config.output is "markdown".

  Same three parts, same region ids, same hash protection. Only the syntax
  differs:

    LaTeX                          Markdown
    \part{...}                     # Part ...
    \section{...}                  ## ...
    \pdocdiagram{x.pdf}{caption}   a ```mermaid fence holding the .mmd source
    \pdoctodo{text}                > **TODO:** text
    \code{name}                    `name`

  Rules that do not change:
    * Write only between a matched begin and end marker. Never move a marker.
    * Add the word `manual` to a begin marker to freeze that region.
    * One date in the whole file: the "Generated" line below.
    * No commit hashes, no talk of how the document was made.
    * Every diagram appears once, as a fence with a "<!-- diagram: name -->"
      line just above it. The fence body must equal docs/diagrams/name.mmd
      exactly. preflight.sh checks this.
  Delete this comment block when writing the real file.
-->

# <PROJECT_NAME>: Project Documentation

Generated <GENERATED_DATE>. Documented through commit `<HEAD_SHORT>`.

<!-- projectdoc:begin id=abstract -->
<ONE_PARAGRAPH_ABSTRACT>
<!-- projectdoc:end id=abstract -->

## Contents

- [Part I: Conceptual Overview](#part-i-conceptual-overview)
- [Part II: Computational and Technical Workflow](#part-ii-computational-and-technical-workflow)
- [Part III: Bibliography and Requirements](#part-iii-bibliography-and-requirements)

# Part I: Conceptual Overview

## What This Application Is

<!-- projectdoc:begin id=part1.what -->
<WHAT_IT_IS>
<!-- projectdoc:end id=part1.what -->

## Why It Was Built

<!-- projectdoc:begin id=part1.why -->
<THE_PROBLEM_AND_THE_REASONING, with no dates, no commit hashes, no "this run">
<!-- projectdoc:end id=part1.why -->

## Core Idea and Scope

<!-- projectdoc:begin id=part1.scope -->
<CORE_IDEA_AND_WHAT_IS_OUT_OF_SCOPE>
<!-- projectdoc:end id=part1.scope -->

## Glossary of Domain Terms

<!-- projectdoc:begin id=part1.glossary -->
**<Term>**: <one to three sentences>
<!-- projectdoc:end id=part1.glossary -->

# Part II: Computational and Technical Workflow

## System Architecture

<!-- projectdoc:begin id=part2.architecture -->
<PROSE>

<!-- diagram: architecture -->
```mermaid
<CONTENTS_OF_docs/diagrams/architecture.mmd>
```
<!-- projectdoc:end id=part2.architecture -->

## Components

<!-- projectdoc:begin id=part2.components -->
<ONE_SUBSECTION_PER_COMPONENT, plus an explicit interface subsection>
<!-- projectdoc:end id=part2.components -->

## Data Flow

<!-- projectdoc:begin id=part2.dataflow -->
<DATA_FLOW>
<!-- projectdoc:end id=part2.dataflow -->

## Data Model and Storage

<!-- projectdoc:begin id=part2.datamodel -->
<DATA_MODEL>
<!-- projectdoc:end id=part2.datamodel -->

## APIs and Endpoints

<!-- projectdoc:begin id=part2.apis -->
<APIS>
<!-- projectdoc:end id=part2.apis -->

## Subsystem Breakdown

<!-- projectdoc:begin id=part2.subsystems -->
<WHAT_EACH_SUBSYSTEM_DOES, with concrete parameters from the source>
<!-- projectdoc:end id=part2.subsystems -->

<!-- A "## Validation and Results" section (id=part2.validation) goes here ONLY
     when the project has real measured results. See SKILL.md, section 5. -->

## External Integrations

<!-- projectdoc:begin id=part2.integrations -->
<EXTERNAL_SERVICES>
<!-- projectdoc:end id=part2.integrations -->

## Security Model

<!-- projectdoc:begin id=part2.security -->
<AUTH_SESSIONS_SECRETS_TRANSPORT>
<!-- projectdoc:end id=part2.security -->

## Deployment and Operational Interface

<!-- projectdoc:begin id=part2.deployment -->
<DEPLOYMENT>
<!-- projectdoc:end id=part2.deployment -->

# Part III: Bibliography and Requirements

## Runtime Dependencies

<!-- projectdoc:begin id=part3.dependencies -->
| Package | Version | Purpose |
| --- | --- | --- |
<!-- projectdoc:end id=part3.dependencies -->

## Development Dependencies

<!-- projectdoc:begin id=part3.devdependencies -->
| Package | Version | Purpose |
| --- | --- | --- |
<!-- projectdoc:end id=part3.devdependencies -->

## External Services and APIs

<!-- projectdoc:begin id=part3.services -->
<SERVICES>
<!-- projectdoc:end id=part3.services -->

## References

<!-- projectdoc:begin id=part3.bibliography -->
<PAPERS_SPECIFICATIONS_AND_RESOURCES_CITED_IN_THE_SOURCE>
<!-- projectdoc:end id=part3.bibliography -->

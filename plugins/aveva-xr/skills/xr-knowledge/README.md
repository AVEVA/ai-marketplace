# xr-knowledge skill

Canonical, version-aware AVEVA XR knowledge for agents that create, edit, or
validate XR Studio projects, FT XML, and XRS.

## Canonical files

- [SKILL.md](SKILL.md)
- [references/xr_bundles.md](references/xr_bundles.md)
- [references/xr_workflow.md](references/xr_workflow.md)
- [references/xr_project.md](references/xr_project.md)
- [references/xml_scene.md](references/xml_scene.md)
- [references/xml_grammar.md](references/xml_grammar.md)
- [references/xml_reference_data.md](references/xml_reference_data.md)
- [references/xml_ft_language_model.json](references/xml_ft_language_model.json)
- [references/xml_node_types.json](references/xml_node_types.json)
- [references/xrs_grammar.md](references/xrs_grammar.md)
- [references/xrs_info.md](references/xrs_info.md)
- [references/xrs_runtime_api.md](references/xrs_runtime_api.md)
- [references/xrs_reference_data.md](references/xrs_reference_data.md)

The XML data files are source-aligned snapshots for the XR Framework 5.3.x
line. Their provenance, lookup rules, and limitations are documented in
[references/xml_reference_data.md](references/xml_reference_data.md).

The XRS references are source-aligned to XR Framework 5.3.x revision
`a0026903ec6745e10d0f32c35d4a91a187f747e3`. Their evidence and maintenance
contract is documented in
[references/xrs_reference_data.md](references/xrs_reference_data.md).

## Consumer contract

Agents consume the domain through [SKILL.md](SKILL.md), which routes each task
to the smallest required reference set.
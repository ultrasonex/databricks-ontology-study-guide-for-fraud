databricks grants update mcp_service system.ai.genie_one_mcp \
  --json '{"changes": [{"principal": "fraud_analysts", "add": ["EXECUTE"]}]}'

# Server URL for the client
https://<workspace-hostname>/ai-gateway/mcp-services/system.ai.genie_one_mcp?o=<workspace-id>

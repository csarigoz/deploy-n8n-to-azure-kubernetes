# Documentation Images (TO-DO)

This directory contains images, diagrams, and visual aids used in the documentation of the n8n AKS deployment.

## Contents

- `architecture.png` - High-level architecture diagram of the n8n deployment on AKS
- `overlay-structure.png` - Visual representation of the Kustomize overlay structure
- `deployment-workflow.png` - Workflow diagram showing the deployment process across environments
- `monitoring-dashboard.png` - Example monitoring dashboard layout

## Guidelines for Adding Images

1. Image Format
   - Use PNG format for diagrams and screenshots
   - Use SVG format for vector graphics when possible
   - Maintain reasonable file sizes (< 500KB for PNG, < 100KB for SVG)

2. Naming Convention
   - Use lowercase letters
   - Separate words with hyphens
   - Be descriptive but concise
   - Include the image type in the name (e.g., `deployment-workflow-diagram.png`)

3. Resolution and Quality
   - Minimum resolution: 1280x720
   - Maximum resolution: 1920x1080
   - Ensure text is readable at 100% zoom

4. Source Files
   - Store source files (e.g., draw.io, Visio) in the `source` subdirectory
   - Include a link to the source file in the image description

## Required Images

The following images should be maintained and updated:

1. Architecture Diagram
   - Shows all major components
   - Includes network flow
   - Highlights security boundaries

2. Environment Structure
   - Shows the relationship between base and overlays
   - Highlights environment-specific configurations
   - Demonstrates the promotion flow

3. Deployment Workflow
   - Step-by-step deployment process
   - Environment promotion stages
   - Validation checkpoints

4. Monitoring Setup
   - Dashboard layout
   - Key metrics and alerts
   - Troubleshooting guides

## Contributing

When adding new images:
1. Follow the naming conventions
2. Update this README
3. Optimize image files for web
4. Include source files when applicable
5. Update related documentation to reference new images 
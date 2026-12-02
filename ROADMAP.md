# Aurora UIX Feature Wishlist

This document outlines potential features and enhancements for Aurora UIX. Rather than a committed roadmap with timelines, 
this is a dynamic wishlist that evolves based on community feedback, adoption patterns, and real-world use cases.

**Note**: Priorities and implementation order will be determined based on community adoption, feature requests, and identified pain points.

## Current Status: v0.1.8

Aurora UIX v0.1.8 is a maintenance release: it closes the flaws of advisory GHSA-527q-522x-79x4, fixes malformed client input, Ash index paging and embeds-many handling, and needs no code changes unless one of the listed changes affects a project; see the What's New guide.

**Recent Changes (v0.1.8)**:
- Records a `where` leaves out no longer open or delete by id, and a `where` bounds select options, many-to-many candidates and one-to-many rows
- A save writes only the fields the form offers for editing, plus keys that start with `_`
- The index filter applies only `filterable?` fields; removed delete actions no longer delete
- Malformed client input, nested validation errors and embeds-many entry edits no longer stop the LiveView
- Ash index pages keep the index's `where`, filter and order

**Previous Release (v0.1.7)**:
- Sort control (field select and direction button) in the mobile card view
- `sort_disabled?` index layout option turns user sorting off
- Attribute-based id selectors (`uix_id_selector/2`) fix delete actions on ids starting with a digit
- `:or_where` and `:select` are no longer accepted as index layout options
- Updated `ash` and `ash_postgres`

**Earlier Release (v0.1.6)**:
- Sortable index column headers
- Predefined field renderers (`:toggle_switch`, `:color`, `:badge`, `:progress_bar`, `:url`, `:rating`) and a `renderers:` map by HTML type
- Live updates across sessions through Phoenix PubSub (`Aurora.Uix.Events`)
- Unsaved-changes guard on the form modal
- `contains` filter condition for text fields
- Multi-value selects as checkbox groups; read-only scalar arrays
- Guide recipe for custom bulk actions on selected rows

**Earlier Release (v0.1.5)**:
- `has_one` and `many_to_many` association support (both backends)
- Runtime component override mechanism (`Aurora.Uix.ComponentsResolver`)
- Per-layout custom field renderers (`index_renderer`, `edit_renderer`, `show_renderer`)
- Ash calculations and aggregates auto-discovered and auto-loaded
- Copyable inputs (copy-to-clipboard for text/textarea fields)

**Earlier Release (v0.1.4)**:
- Improved Ash framework compatibility

**Earlier Release (v0.1.3)**:
- Ash Framework integration with full CRUD support
- Automatic adapter detection for Ash resources
- Support for Ash actions and changesets

**Previous Release (v0.1.2)**:
- Record navigation feature with next/previous controls
- Option to disable record navigation when needed

**Earlier Release (v0.1.1)**:
- Show view now uses LiveComponent instead of standalone LiveView module
- Updated routing to handle show/edit actions through Index module
- Foundation for implementing record navigation in modals

**Initial Release (v0.1.0)**:
- Core low-code CRUD UI generation framework
- Metadata-driven configuration
- Compile-time code generation
- Extensible template system

---

## Feature Wishlist

### Layout representation with primitives
```elixir
# Option 1: Groups and sections are shown with very similar syntax
# Sections are enclose within a parent curly brackets, and contains only tuples
# Groups are just a tuple
[
  [:reference, :description], # <- Inline
  [:quantity, :price],
  {{"Section 1", [:valid, :invalid]}, {"Section 2", [:state]}}, # <- Sections
  {"Text" => [:one, :two]} # <- Groups
]

# Option 2: Easier to parse
[
  [:reference, :description], # <- Inline
  [:quantity, :price],
  {{"Section 1", [:valid, :invalid]}, {"Section 2", [:state]}}, # <- Sections
  %{"Text" => [:one, :two]} # <- Groups?
]
```

### Enhanced Rendering Components

**Objective**: Expand the library of pre-built UI components and improve rendering flexibility.

**Ideas**:
- Additional form input types (multi-select, date picker, time picker, rich text editor)
- Advanced table features (column visibility toggle, custom cell rendering, sub-rows)
- Chart and data visualization components
- Modal and sidebar components with customizable triggers
- Progress bars and status indicators
- Custom component injection points in generated layouts

**Why**: Developers can build more sophisticated UIs without custom component creation.

---

### Simplified Template Creation

**Objective**: Lower the barrier to creating custom templates with better defaults and clearer patterns.

**Ideas**:
- Template scaffold generator (`mix auix.gen.template`)
- Pre-built Bootstrap template (easier CSS framework integration)
- Better documentation on template callback structure
- Template inheritance/composition support
- Hot-reload support for template development

**Why**: Custom template creation becomes accessible to more developers.

---

### Theme Normalization & Adoption

**Objective**: Standardize theme system and make theme creation easier.

**Ideas**:
- Unified theme configuration API
- Theme variable system (colors, spacing, typography)
- Automatic theme documentation generation
- Theme preview/testing utilities
- Community theme registry integration
- Support for Tailwind CSS, Bootstrap, and Bulma themes

**Why**: Easier theme customization and community theme sharing.

---


### Advanced Filtering & Query Builder

**Objective**: Enable more sophisticated data filtering without code generation.

**Ideas**:
- Visual query builder in index views
- Saved filter support
- Filter templates and presets
- Advanced search with full-text support
- Filter export/import
- Dynamic filter field generation from schema

**Why**: End users can slice and dice data without developer involvement.

---

### Performance Optimizations

**Objective**: Ensure Aurora UIX scales to large datasets and complex UIs.

**Ideas**:
- Virtual scrolling for large tables
- Database query optimization (eager loading, pagination strategies)
- Lazy-loading for nested associations
- Caching strategies for metadata
- LiveView component splitting for better performance
- Render performance profiling tools

**Why**: Aurora UIX-powered applications remain performant at scale.

---

### Enhanced Association Management

**Objective**: Deeper support for complex relationship workflows.

**Ideas**:
- Polymorphic associations
- Association cascades (add/delete multiple related records)
- Batch association updates
- Association preview/inline editing
- Cross-resource references

**Why**: Complex data models work seamlessly with Aurora UIX.

---

### Workflow & State Management

**Objective**: Support complex application workflows and state transitions.

**Ideas**:
- State machine integration
- Workflow step indicators
- Multi-step forms with progress tracking
- Conditional field visibility based on state
- Approval workflows
- Audit trail generation

**Why**: Aurora UIX can handle enterprise-level workflows.

---

### API & Mobile Support

**Objective**: Extend Aurora UIX beyond traditional web UIs.

**Ideas**:
- GraphQL API generation from metadata
- REST API scaffolding
- Mobile app scaffolding (React Native, Flutter)
- Headless UI support (components without styling)
- JSON API specification compliance

**Why**: Aurora UIX metadata can power multiple interfaces.

---

### Integration Ecosystem

**Objective**: First-class integrations with popular Elixir/Phoenix tools.

**Ideas**:
- Absinthe GraphQL integration
- Ecto Embedded schema enhancements
- Pow authentication integration
- Coherence role-based access control
- Gettext advanced translation features
- Analytics/telemetry hooks

**Why**: Developers spend less time on boilerplate integration.

---

## Exploratory Ideas

These are exciting concepts that warrant further investigation based on community interest:

- **AI-Powered UI Generation**: Generate metadata and layouts from natural language descriptions
- **Visual UI Builder**: Drag-and-drop interface for creating layouts
- **Real-Time Collaboration**: Multi-user editing with conflict resolution
- **Offline Support**: Sync local changes when connectivity returns
- **Mobile-First Themes**: Native-feeling mobile interfaces
- **No-Code Admin Panels**: Generate complete admin panels from just schema definitions

---

## How to Contribute

Aurora UIX is open-source and welcomes contributions. If you're interested in working on any feature from this wishlist:

1. **Open an Issue**: Discuss your implementation approach
2. **Check for PRs**: Make sure no one is already working on it
3. **Follow Guidelines**: See CONTRIBUTING.md for development standards
4. **Start Small**: Tackle smaller features before complex ones

**Contribution priorities**:
- Community-requested features with active use cases
- Bug fixes and stability improvements
- Documentation improvements
- Performance enhancements

---

## Prioritization Process

Features will be prioritized based on:

1. **Community Demand**: Number and strength of feature requests
2. **Use Case Validation**: Real-world problems the feature solves
3. **Implementation Effort**: Estimated complexity and resource requirements
4. **Strategic Alignment**: Fit with Aurora UIX's core mission
5. **Ecosystem Impact**: Benefits to the broader Elixir/Phoenix community

---

## Feedback & Feature Requests

Have ideas or requests? We'd love to hear from you:

- **GitHub Issues**: For feature requests and discussions
- **GitHub Discussions**: For broader topic conversations
- **Community Chat**: Join our community channels
- **Email**: suggestions@wadvanced.com

Your feedback helps shape the future of Aurora UIX!

---

## Version Support Policy

- **v0.x**: Active development, breaking changes possible based on feedback
- **v1.x**: Stable API, backwards compatibility maintained where practical
- **Security fixes**: Applied to current and previous minor versions
- **Bug fixes**: Applied to current minor version, critical bugs to previous version

Thank you for using Aurora UIX! 🚀

# Changelog

All notable changes to `moonrockz/xaml` are listed here, newest first.
Versions follow [Semantic Versioning](https://semver.org); while the version
is 0.x, a minor release can contain breaking changes.

<!-- git-cliff: end of header -->

## [0.1.0] - 2026-12-04

The first release. It has three modules, which need MoonBit 1.0.0-rc1:

- **`moonrockz/xaml`** reads and writes XAML. `from_text` creates a value of your struct or enum from a document, and `to_text` writes it
  as one, with shared objects, names and references. Below that are readers and writers of XAML node streams, markup extensions, type
  converters and markup compatibility, with the behaviour of System.Xaml. The README lists the differences.
- **`moonrockz/xaml-codegen`** is a program for a build rule. It writes the description of a type from attributes such as
  `#xaml.type(namespace="urn:tasks")` in its declaration.
- **`moonrockz/dependency-object`** has dependency properties with coercion, change handlers and inheritance in a logical tree, routed
  events and property paths, as in WPF. It does not need XAML, and XAML documents can create its objects.

The libraries run on wasm, wasm-gc, js and native. The website is <https://moonrockz.github.io/xaml/>.

### 🚀 Features

- Add XAML loading and saving, dependency objects, routed events and property paths ([#1](https://github.com/moonrockz/xaml/pull/1)) by @DamianReeves
- Add a website and a logo ([#3](https://github.com/moonrockz/xaml/pull/3)) by @DamianReeves
- Read and write MoonBit types with a short description ([#5](https://github.com/moonrockz/xaml/pull/5)) by @DamianReeves
- Write the codecs of MoonBit types from attributes ([#7](https://github.com/moonrockz/xaml/pull/7)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Choose Milky2018/xml for XML parsing by @DamianReeves

### 🏗️ Build and CI

- Move to MoonBit 1.0.0-rc1 ([#4](https://github.com/moonrockz/xaml/pull/4)) by @DamianReeves

### ⚙️ Maintenance

- Scaffold the moonrockz/xaml repository by @DamianReeves
- *(openspec)* Archive the five completed changes ([#2](https://github.com/moonrockz/xaml/pull/2)) by @DamianReeves
- *(openspec)* Archive the change that adds codecs ([#6](https://github.com/moonrockz/xaml/pull/6)) by @DamianReeves
- *(openspec)* Archive the change that adds the generator ([#8](https://github.com/moonrockz/xaml/pull/8)) by @DamianReeves

import Foundation
import IOKit

func registryProperty(_ entry: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

func registryChildren<T>(
    ofPath path: String, plane: String, _ transform: (io_registry_entry_t) -> T?
) -> [T] {
    let parent = IORegistryEntryFromPath(kIOMainPortDefault, path)
    guard parent != 0 else { return [] }
    defer { IOObjectRelease(parent) }
    return registryChildren(of: parent, plane: plane, transform)
}

func registryChildren<T>(
    of parent: io_registry_entry_t, plane: String, _ transform: (io_registry_entry_t) -> T?
) -> [T] {
    var iterator: io_iterator_t = 0
    guard IORegistryEntryGetChildIterator(parent, plane, &iterator) == KERN_SUCCESS else { return [] }
    return entries(of: iterator, transform)
}

func registryServices<T>(ofClass name: String, _ transform: (io_registry_entry_t) -> T?) -> [T] {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iterator) == KERN_SUCCESS
    else { return [] }
    return entries(of: iterator, transform)
}

private func entries<T>(of iterator: io_iterator_t, _ transform: (io_registry_entry_t) -> T?) -> [T] {
    defer { IOObjectRelease(iterator) }
    var results: [T] = []
    while case let entry = IOIteratorNext(iterator), entry != 0 {
        defer { IOObjectRelease(entry) }
        if let result = transform(entry) { results.append(result) }
    }
    return results
}

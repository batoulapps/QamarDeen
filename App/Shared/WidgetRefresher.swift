//
//  WidgetRefresher.swift
//  QamarDeen
//

import WidgetKit

/// Nudges the widget after something it displays has changed.
///
/// The app's own views observe Core Data and update themselves; a widget in
/// another process does not. Anything that logs activity or changes prayer time
/// settings should call this, or the home screen keeps showing yesterday's
/// answer until its timeline happens to roll over.
enum WidgetRefresher {

    static func reload() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}

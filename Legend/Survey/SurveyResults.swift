//
//  SurveyResults.swift
//  Survey module
//
//  A survey's results, question by question: ranked bars for picked answers, a summary for numbers, the words for
//  short answers, and a scatter chart of any two number questions against each other.
//  Part of the portable module: the host hands over the answers (one list per person) and an optional note.
//  REM: his idea, 2026-10-30: "maybe a survey pie chart or scatterpoint chart?" Picked answers are ranked bars, not a
//  pie: bars on one baseline compare more exactly than slices (dataviz guidance), largest first, one hue, each bar
//  labeled with its count.

import Charts
import SwiftUI

struct SurveyResults: View {
    let survey: Survey
    var note: String?
    let load: () async throws -> [[SurveyAnswer]]

    @State private var responses: [[SurveyAnswer]]?
    @State private var problem: String?
    @State private var scatterX: UUID?
    @State private var scatterY: UUID?

    private var numberQuestions: [SurveyQuestion] { survey.questions.filter { $0.kind == .number } }

    var body: some View {
        List {
            if let problem {
                Section { Text(problem).font(SurveyFont.body).foregroundStyle(.red) }
            } else if let responses {
                Section {
                    Text(responses.count == 1 ? "1 person answered" : "\(responses.count) people answered")
                        .font(SurveyFont.bodyBold)
                } footer: {
                    if let note { Text(note).font(SurveyFont.body) }
                }
                ForEach(survey.questions) { question in
                    Section {
                        results(for: question, in: responses)
                    } header: {
                        Text(question.prompt).font(SurveyFont.body).textCase(nil)
                    }
                }
                if numberQuestions.count >= 2 {
                    scatterSection(responses)
                }
            } else {
                Section { ProgressView() }
            }
        }
        .navigationTitle("Results")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard responses == nil else { return }
            do {
                responses = try await load().filter { !$0.isEmpty }
            } catch {
                problem = error.localizedDescription
            }
        }
        .refreshable {
            if let fresh = try? await load() { responses = fresh.filter { !$0.isEmpty } }
        }
    }

    // MARK: One question

    @ViewBuilder
    private func results(for question: SurveyQuestion, in responses: [[SurveyAnswer]]) -> some View {
        let given = responses.compactMap { $0.first { $0.question == question.prompt }?.answer }
        if given.isEmpty {
            Text("No answers yet.").font(SurveyFont.body).foregroundStyle(.secondary)
        } else {
            switch question.kind {
            case .pickOne, .pickSeveral:
                RankedBars(rows: counts(for: question, given: given))
            case .number:
                let values = given.compactMap(number)
                if values.isEmpty {
                    Text("No numbers yet.").font(SurveyFont.body).foregroundStyle(.secondary)
                } else {
                    LabeledContent("Average", value: format(values.reduce(0, +) / Double(values.count))).font(SurveyFont.body)
                    LabeledContent("Lowest", value: format(values.min() ?? 0)).font(SurveyFont.body)
                    LabeledContent("Highest", value: format(values.max() ?? 0)).font(SurveyFont.body)
                }
            case .shortAnswer:
                ForEach(Array(given.enumerated()), id: \.offset) { _, text in
                    Text(text).font(SurveyFont.body)
                }
            }
        }
    }

    /// How many people gave each answer, largest first. Pick-several answers are stored joined by ", ".
    private func counts(for question: SurveyQuestion, given: [String]) -> [RankedBars.Row] {
        var tally: [String: Int] = [:]
        for answer in given {
            let parts = answer == "None" ? ["None"] : answer.components(separatedBy: ", ")
            for part in parts { tally[part, default: 0] += 1 }
        }
        // REM: every answer the question offers shows, even at zero, so "nobody picked this" is visible too.
        var rows = question.choices.map { RankedBars.Row(label: $0.label, count: tally[$0.label] ?? 0) }
        let known = Set(question.choices.map(\.label))
        for (label, count) in tally where !known.contains(label) {
            rows.append(RankedBars.Row(label: label, count: count))
        }
        return rows.sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }
    }

    // MARK: Scatter

    private func scatterSection(_ responses: [[SurveyAnswer]]) -> some View {
        let xQuestion = numberQuestions.first { $0.id == scatterX } ?? numberQuestions[0]
        let yQuestion = numberQuestions.first { $0.id == scatterY } ?? numberQuestions[1]
        let points: [ScatterPlot.Point] = responses.enumerated().compactMap { index, person in
            guard let x = person.first(where: { $0.question == xQuestion.prompt }).flatMap({ number($0.answer) }),
                  let y = person.first(where: { $0.question == yQuestion.prompt }).flatMap({ number($0.answer) }) else { return nil }
            return ScatterPlot.Point(id: index, x: x, y: y)
        }
        return Section {
            Picker("Across", selection: Binding(get: { xQuestion.id }, set: { scatterX = $0 })) {
                ForEach(numberQuestions) { Text($0.prompt).font(SurveyFont.body).lineLimit(1).tag($0.id) }
            }
            .font(SurveyFont.body)
            Picker("Up", selection: Binding(get: { yQuestion.id }, set: { scatterY = $0 })) {
                ForEach(numberQuestions) { Text($0.prompt).font(SurveyFont.body).lineLimit(1).tag($0.id) }
            }
            .font(SurveyFont.body)
            if points.isEmpty {
                Text("Nobody has answered both yet.").font(SurveyFont.body).foregroundStyle(.secondary)
            } else {
                ScatterPlot(points: points, xTitle: xQuestion.prompt, yTitle: yQuestion.prompt)
            }
        } header: {
            Text("Two answers compared").font(SurveyFont.body).textCase(nil)
        } footer: {
            Text("Each dot is one person. Touch the chart to read a dot.").font(SurveyFont.body)
        }
    }

    private func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

/// The one chart color: blue, stepped for light and dark (the dataviz reference palette's slot 1).
enum SurveyChartColor {
    static let mark = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x39 / 255, green: 0x87 / 255, blue: 0xE5 / 255, alpha: 1)
            : UIColor(red: 0x2A / 255, green: 0x78 / 255, blue: 0xD6 / 255, alpha: 1)
    })
}

/// Horizontal bars, one per answer, largest first, each labeled with its count.
struct RankedBars: View {
    struct Row: Identifiable {
        var id: String { label }
        let label: String
        let count: Int
    }

    let rows: [Row]

    var body: some View {
        Chart(rows) { row in
            BarMark(x: .value("People", row.count), y: .value("Answer", row.label))
                .foregroundStyle(SurveyChartColor.mark)
                .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4))
                .annotation(position: .trailing, spacing: 6) {
                    Text("\(row.count)").font(SurveyFont.body).foregroundStyle(.primary)
                }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks { _ in
                AxisValueLabel().font(SurveyFont.body).foregroundStyle(.primary)
            }
        }
        .chartXScale(domain: 0...max(1, (rows.map(\.count).max() ?? 1)) + 1)
        .frame(height: CGFloat(max(rows.count, 1)) * 48)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }
}

/// Every person as a dot: one number question across, another up. Touch to read the nearest dot.
struct ScatterPlot: View {
    struct Point: Identifiable {
        let id: Int
        let x: Double
        let y: Double
    }

    let points: [Point]
    let xTitle: String
    let yTitle: String
    @State private var touchedX: Double?

    private var nearest: Point? {
        guard let touchedX else { return nil }
        return points.min { abs($0.x - touchedX) < abs($1.x - touchedX) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(points) { point in
                    PointMark(x: .value(xTitle, point.x), y: .value(yTitle, point.y))
                        .foregroundStyle(SurveyChartColor.mark)
                        .symbolSize(90)
                }
                if let nearest {
                    RuleMark(x: .value(xTitle, nearest.x))
                        .foregroundStyle(.secondary.opacity(0.4))
                    PointMark(x: .value(xTitle, nearest.x), y: .value(yTitle, nearest.y))
                        .foregroundStyle(SurveyChartColor.mark)
                        .symbolSize(220)
                }
            }
            .chartXSelection(value: $touchedX)
            .chartXAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                    AxisValueLabel().font(SurveyFont.body)
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                    AxisValueLabel().font(SurveyFont.body)
                }
            }
            .frame(height: 280)
            Text(nearest.map { "\(format($0.x)) across, \(format($0.y)) up" } ?? "Across: \(xTitle) · Up: \(yTitle)")
                .font(SurveyFont.body)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

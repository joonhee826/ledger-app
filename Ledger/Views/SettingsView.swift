import SwiftUI
import SwiftData
import UIKit
import UserNotifications

struct SettingsView: View {
    @AppStorage("eveningOn") private var eveningOn = true
    @AppStorage("eveningMinutes") private var eveningMinutes = 22 * 60
    @AppStorage("morningOn") private var morningOn = true
    @AppStorage("morningMinutes") private var morningMinutes = 9 * 60
    @AppStorage("subNotifyOn") private var subNotifyOn = true

    @Query private var subs: [Subscription]
    @State private var authStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if authStatus == .denied {
                        Button("알림이 꺼져 있어. 설정에서 허용하기") { openSystemSettings() }
                            .foregroundStyle(.orange)
                    } else if authStatus == .notDetermined {
                        Button("알림 허용하기") {
                            Task {
                                _ = await NotificationManager.requestPermission()
                                await refresh()
                            }
                        }
                    }

                    Toggle("저녁 알림 · 오늘의 지출 제출", isOn: $eveningOn)
                    if eveningOn {
                        DatePicker("시간", selection: timeBinding($eveningMinutes),
                                   displayedComponents: .hourAndMinute)
                    }

                    Toggle("아침 알림 · 어제의 지출 제출", isOn: $morningOn)
                    if morningOn {
                        DatePicker("시간", selection: timeBinding($morningMinutes),
                                   displayedComponents: .hourAndMinute)
                    }

                    Toggle("정기구독 결제 하루 전 알림", isOn: $subNotifyOn)
                } header: {
                    Text("알림")
                } footer: {
                    Text("매일 정해진 시간에 알림이 와. 알림을 누르면 바로 가져오기 화면이 열려.")
                }

                Section("관리") {
                    NavigationLink {
                        SubscriptionsView()
                    } label: {
                        Label("정기구독", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
            }
            .navigationTitle("설정")
            .task { await refresh() }
            .onChange(of: eveningOn) { Task { await NotificationManager.rescheduleDaily() } }
            .onChange(of: eveningMinutes) { Task { await NotificationManager.rescheduleDaily() } }
            .onChange(of: morningOn) { Task { await NotificationManager.rescheduleDaily() } }
            .onChange(of: morningMinutes) { Task { await NotificationManager.rescheduleDaily() } }
            .onChange(of: subNotifyOn) { Task { await NotificationManager.refreshSubscriptions(subs) } }
        }
    }

    private func refresh() async {
        authStatus = await NotificationManager.status()
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    /// 분 단위(0~1439)로 저장한 시간을 DatePicker에 연결
    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes.wrappedValue / 60,
                                      minute: minutes.wrappedValue % 60,
                                      second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}

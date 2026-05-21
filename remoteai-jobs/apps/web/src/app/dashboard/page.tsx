"use client";

import { useUser } from "@clerk/nextjs";
import { useQuery } from "@tanstack/react-query";
import { motion } from "framer-motion";
import { Briefcase, Target, TrendingUp, MessageSquare, Upload, Bell } from "lucide-react";
import Link from "next/link";

async function fetchMatches() {
  const res = await fetch("/api/jobs/matches", { credentials: "include" });
  if (!res.ok) throw new Error("Failed to fetch matches");
  return res.json();
}

async function fetchResume() {
  const res = await fetch("/api/resume/primary", { credentials: "include" });
  if (!res.ok) return null;
  return res.json();
}

export default function DashboardPage() {
  const { user } = useUser();
  const { data: matchData, isLoading: matchLoading } = useQuery({ queryKey: ["matches"], queryFn: fetchMatches });
  const { data: resume } = useQuery({ queryKey: ["resume"], queryFn: fetchResume });

  const stats = [
    { icon: Briefcase, label: "Today's Matches", value: matchData?.matches?.length ?? 0, sub: matchData?.plan === "free" ? `of ${matchData?.daily_limit?.max}` : "unlimited" },
    { icon: Target, label: "Resume Health", value: resume?.health_score ? `${resume.health_score}/100` : "—", sub: resume ? "Upload detected" : "Upload resume" },
    { icon: TrendingUp, label: "Avg Match Score", value: matchData?.matches?.length ? `${Math.round(matchData.matches.reduce((a: number, m: any) => a + m.score, 0) / matchData.matches.length)}%` : "—", sub: "Today" },
    { icon: MessageSquare, label: "AI Chats Today", value: "—", sub: "10/day on free" },
  ];

  return (
    <div className="min-h-screen bg-zinc-950">
      <nav className="fixed top-0 inset-x-0 z-50 glass border-b border-white/5 px-6 h-16 flex items-center justify-between">
        <span className="font-space-grotesk font-bold text-xl gradient-text">RemoteAI Jobs</span>
        <div className="flex items-center gap-4">
          <Link href="/jobs" className="text-sm text-zinc-400 hover:text-white">Browse</Link>
          <Link href="/chat" className="text-sm text-zinc-400 hover:text-white">AI Chat</Link>
          <Link href="/billing" className="text-sm text-zinc-400 hover:text-white">Billing</Link>
          <div className="w-8 h-8 rounded-full bg-violet-600/30 flex items-center justify-center text-sm font-medium">
            {user?.firstName?.[0] ?? "U"}
          </div>
        </div>
      </nav>

      <div className="pt-24 px-6 max-w-7xl mx-auto">
        <motion.div initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} className="mb-8">
          <h1 className="text-2xl font-bold font-space-grotesk">
            Good {new Date().getHours() < 12 ? "morning" : new Date().getHours() < 18 ? "afternoon" : "evening"}, {user?.firstName ?? "there"}
          </h1>
          <p className="text-zinc-400 mt-1">Here's your AI-powered job dashboard</p>
        </motion.div>

        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4 mb-8">
          {stats.map((stat, i) => (
            <motion.div key={stat.label} initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: i * 0.05 }}
              className="glass-card p-4">
              <div className="flex items-center gap-2 mb-2">
                <stat.icon size={14} className="text-violet-400" />
                <span className="text-xs text-zinc-400">{stat.label}</span>
              </div>
              <p className="text-2xl font-bold font-space-grotesk">{stat.value}</p>
              <p className="text-xs text-zinc-500 mt-0.5">{stat.sub}</p>
            </motion.div>
          ))}
        </div>

        {!resume && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="glass-card p-6 mb-8 border border-violet-500/20">
            <div className="flex items-center justify-between">
              <div>
                <h3 className="font-semibold mb-1">Upload your resume to get started</h3>
                <p className="text-sm text-zinc-400">Our AI will analyze it and find your best matches instantly.</p>
              </div>
              <Link href="/resume" className="flex items-center gap-2 px-4 py-2 rounded-lg bg-violet-600 hover:bg-violet-500 text-white text-sm font-medium transition-colors">
                <Upload size={14} /> Upload Resume
              </Link>
            </div>
          </motion.div>
        )}

        <div className="grid lg:grid-cols-3 gap-6">
          <div className="lg:col-span-2">
            <h2 className="text-lg font-semibold mb-4">AI Matches</h2>
            {matchLoading ? (
              <div className="space-y-3">
                {[...Array(3)].map((_, i) => (
                  <div key={i} className="glass-card p-4 animate-pulse h-24" />
                ))}
              </div>
            ) : matchData?.matches?.length === 0 ? (
              <div className="glass-card p-8 text-center text-zinc-500">
                <Briefcase size={32} className="mx-auto mb-3 opacity-30" />
                <p>Upload your resume to see AI-matched jobs here</p>
              </div>
            ) : (
              <div className="space-y-3">
                {(matchData?.matches ?? []).slice(0, 5).map((m: any, i: number) => (
                  <motion.div key={m.job?.id ?? i} initial={{ opacity: 0, x: -10 }} animate={{ opacity: 1, x: 0 }} transition={{ delay: i * 0.07 }}
                    className="glass-card p-4 hover:border-violet-500/30 transition-all cursor-pointer">
                    <div className="flex items-start justify-between">
                      <div>
                        <h3 className="font-medium">{m.job?.title}</h3>
                        <p className="text-sm text-zinc-400">{m.job?.company}</p>
                        {m.highlights?.[0] && <p className="text-xs text-violet-400 mt-1">{m.highlights[0]}</p>}
                      </div>
                      <div className="text-right">
                        <span className="text-lg font-bold text-violet-400">{Math.round(m.score)}%</span>
                        <p className="text-xs text-zinc-500">match</p>
                      </div>
                    </div>
                  </motion.div>
                ))}
              </div>
            )}
          </div>

          <div>
            <h2 className="text-lg font-semibold mb-4">Quick Actions</h2>
            <div className="space-y-3">
              {[
                { icon: Upload, label: "Update Resume", href: "/resume" },
                { icon: MessageSquare, label: "AI Career Chat", href: "/chat" },
                { icon: Bell, label: "Job Alerts", href: "/settings/alerts" },
                { icon: TrendingUp, label: "Upgrade to Pro", href: "/billing" },
              ].map((action) => (
                <Link key={action.label} href={action.href}
                  className="flex items-center gap-3 glass-card p-3 hover:border-violet-500/20 transition-all">
                  <action.icon size={16} className="text-violet-400" />
                  <span className="text-sm">{action.label}</span>
                </Link>
              ))}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

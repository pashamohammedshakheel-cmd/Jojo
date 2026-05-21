"use client";

import { motion } from "framer-motion";
import Link from "next/link";
import { Zap, Shield, Globe, ChevronRight, Star, Users, Briefcase } from "lucide-react";

const FEATURES = [
  { icon: Zap, title: "AI Matching", description: "Semantic search matches your resume to jobs in seconds, not hours." },
  { icon: Shield, title: "Verified Remote", description: "Every listing is verified. No bait-and-switch hybrid roles." },
  { icon: Globe, title: "Global Reach", description: "Jobs from 500+ companies across 80+ countries, updated every 15 minutes." },
];

const STATS = [
  { label: "Active Jobs", value: "24,000+" },
  { label: "Companies", value: "500+" },
  { label: "Job Seekers", value: "50,000+" },
  { label: "Avg. Match Score", value: "89%" },
];

const PLANS = [
  { name: "Free", price: "$0", period: "/mo", cta: "Get Started", href: "/signup", highlight: false, features: ["5 AI matches/day", "Resume upload", "Email alerts", "Community board"] },
  { name: "Pro", price: "$29", period: "/mo", cta: "Start Free Trial", href: "/signup?plan=pro", highlight: true, features: ["Unlimited matches", "Auto-apply workflows", "Interview simulator", "GPT-4.1 powered", "Salary predictions"] },
  { name: "Teams", price: "$99", period: "/mo", cta: "Contact Sales", href: "/contact", highlight: false, features: ["Everything in Pro", "Recruiter portal", "Team billing", "Priority support"] },
];

export default function HomePage() {
  return (
    <main className="min-h-screen overflow-hidden">
      <nav className="fixed top-0 inset-x-0 z-50 glass border-b border-white/5">
        <div className="max-w-7xl mx-auto px-6 h-16 flex items-center justify-between">
          <span className="font-space-grotesk font-bold text-xl gradient-text">RemoteAI Jobs</span>
          <div className="flex items-center gap-4">
            <Link href="/jobs" className="text-sm text-zinc-400 hover:text-white transition-colors">Browse Jobs</Link>
            <Link href="/pricing" className="text-sm text-zinc-400 hover:text-white transition-colors">Pricing</Link>
            <Link href="/login" className="text-sm text-zinc-400 hover:text-white transition-colors">Sign In</Link>
            <Link href="/signup" className="px-4 py-2 rounded-lg bg-violet-600 hover:bg-violet-500 text-white text-sm font-medium transition-colors">
              Get Started Free
            </Link>
          </div>
        </div>
      </nav>

      <section className="pt-32 pb-20 px-6 relative">
        <div className="absolute inset-0 bg-gradient-to-b from-violet-950/30 via-transparent to-transparent pointer-events-none" />
        <div className="absolute top-20 left-1/2 -translate-x-1/2 w-[800px] h-[400px] bg-violet-600/10 rounded-full blur-3xl pointer-events-none" />

        <div className="max-w-4xl mx-auto text-center relative">
          <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.5 }}>
            <span className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-violet-500/10 border border-violet-500/20 text-violet-400 text-xs font-medium mb-8">
              <Star size={10} className="fill-current" /> AI-powered · Verified remote · Updated every 15 min
            </span>
          </motion.div>

          <motion.h1 initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.5, delay: 0.1 }}
            className="text-5xl md:text-7xl font-bold font-space-grotesk tracking-tight mb-6">
            Find your perfect<br />
            <span className="gradient-text">remote job with AI</span>
          </motion.h1>

          <motion.p initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.5, delay: 0.2 }}
            className="text-lg md:text-xl text-zinc-400 mb-10 max-w-2xl mx-auto">
            Upload your resume. Our AI matches you with verified remote roles in seconds — not job boards that bury you in irrelevant listings.
          </motion.p>

          <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.5, delay: 0.3 }}
            className="flex flex-col sm:flex-row items-center justify-center gap-4">
            <Link href="/signup" className="flex items-center gap-2 px-8 py-3.5 rounded-xl bg-violet-600 hover:bg-violet-500 text-white font-semibold text-lg transition-all glow">
              Get Started Free <ChevronRight size={18} />
            </Link>
            <Link href="/jobs" className="px-8 py-3.5 rounded-xl glass-hover text-zinc-300 font-semibold text-lg">
              Browse Jobs
            </Link>
          </motion.div>

          <p className="mt-4 text-sm text-zinc-500">Free forever. No credit card required.</p>
        </div>
      </section>

      <section className="py-12 px-6 border-y border-white/5">
        <div className="max-w-5xl mx-auto grid grid-cols-2 md:grid-cols-4 gap-8">
          {STATS.map((stat, i) => (
            <motion.div key={stat.label} initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: i * 0.1 }} className="text-center">
              <p className="text-3xl font-bold font-space-grotesk gradient-text">{stat.value}</p>
              <p className="text-sm text-zinc-400 mt-1">{stat.label}</p>
            </motion.div>
          ))}
        </div>
      </section>

      <section className="py-20 px-6">
        <div className="max-w-6xl mx-auto">
          <h2 className="text-3xl font-bold text-center font-space-grotesk mb-12">Why RemoteAI Jobs?</h2>
          <div className="grid md:grid-cols-3 gap-6">
            {FEATURES.map((f, i) => (
              <motion.div key={f.title} initial={{ opacity: 0, y: 20 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ delay: i * 0.1 }}
                className="glass-card p-6 glow-sm">
                <div className="w-10 h-10 rounded-lg bg-violet-600/20 flex items-center justify-center mb-4">
                  <f.icon size={20} className="text-violet-400" />
                </div>
                <h3 className="font-semibold text-white mb-2">{f.title}</h3>
                <p className="text-zinc-400 text-sm leading-relaxed">{f.description}</p>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      <section id="pricing" className="py-20 px-6">
        <div className="max-w-5xl mx-auto">
          <h2 className="text-3xl font-bold text-center font-space-grotesk mb-4">Simple pricing</h2>
          <p className="text-center text-zinc-400 mb-12">Start free. Upgrade when you need more.</p>
          <div className="grid md:grid-cols-3 gap-6">
            {PLANS.map((plan, i) => (
              <motion.div key={plan.name} initial={{ opacity: 0, y: 20 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ delay: i * 0.1 }}
                className={`relative rounded-xl p-6 border ${plan.highlight ? "border-violet-500/50 bg-violet-600/10 glow" : "border-white/10 bg-white/5"}`}>
                {plan.highlight && (
                  <span className="absolute -top-3 left-1/2 -translate-x-1/2 px-3 py-0.5 rounded-full bg-violet-600 text-white text-xs font-medium">Most Popular</span>
                )}
                <h3 className="font-bold text-lg font-space-grotesk">{plan.name}</h3>
                <div className="flex items-baseline gap-1 mt-2 mb-4">
                  <span className="text-4xl font-bold">{plan.price}</span>
                  <span className="text-zinc-400 text-sm">{plan.period}</span>
                </div>
                <ul className="space-y-2 mb-6">
                  {plan.features.map((f) => (
                    <li key={f} className="flex items-center gap-2 text-sm text-zinc-300">
                      <span className="text-violet-400">✓</span> {f}
                    </li>
                  ))}
                </ul>
                <Link href={plan.href} className={`block text-center py-2.5 rounded-lg font-medium text-sm transition-colors ${plan.highlight ? "bg-violet-600 hover:bg-violet-500 text-white" : "bg-white/10 hover:bg-white/15 text-white"}`}>
                  {plan.cta}
                </Link>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      <footer className="border-t border-white/5 py-12 px-6 text-center text-zinc-500 text-sm">
        <p>© 2025 RemoteAI Jobs · <Link href="/privacy" className="hover:text-white">Privacy</Link> · <Link href="/terms" className="hover:text-white">Terms</Link> · MIT License</p>
      </footer>
    </main>
  );
}

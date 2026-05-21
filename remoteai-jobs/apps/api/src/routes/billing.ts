import { Router } from "express";
import Stripe from "stripe";
import { z } from "zod";
import { createClient } from "@supabase/supabase-js";
import { requireAuth } from "../middleware/auth";

export const billingRouter = Router();

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!, {
  apiVersion: "2024-11-20.acacia",
});

const PLANS = [
  {
    id: "free",
    name: "Free",
    price_monthly: 0,
    features: ["5 AI matches/day", "Resume upload", "Community board", "Email alerts", "Basic dashboard"],
  },
  {
    id: "starter",
    name: "Starter",
    price_monthly: 9,
    price_yearly: 90,
    stripe_price_monthly: process.env.STRIPE_PRICE_STARTER,
    features: ["50 matches/day", "AI cover letters (10/mo)", "ATS score", "No watermarks", "Faster queue"],
  },
  {
    id: "pro",
    name: "Pro",
    price_monthly: 29,
    price_yearly: 290,
    stripe_price_monthly: process.env.STRIPE_PRICE_PRO,
    features: ["Unlimited matches", "Auto-apply workflows", "Interview simulator", "Salary predictions", "GPT-4.1"],
  },
  {
    id: "teams",
    name: "Teams",
    price_monthly: 99,
    price_yearly: 990,
    seats: 5,
    stripe_price_monthly: process.env.STRIPE_PRICE_TEAMS,
    features: ["Everything in Pro", "Recruiter analytics", "Team billing", "Priority support", "SSO ready"],
  },
];

billingRouter.get("/plans", (_req, res) => {
  res.json({ plans: PLANS });
});

const checkoutSchema = z.object({
  plan_id: z.enum(["starter", "pro", "teams"]),
  billing_cycle: z.enum(["monthly", "yearly"]).default("monthly"),
});

billingRouter.post("/checkout", requireAuth, async (req, res, next) => {
  try {
    const { plan_id, billing_cycle } = checkoutSchema.parse(req.body);
    const user = (req as any).user;
    const plan = PLANS.find((p) => p.id === plan_id);

    if (!plan?.stripe_price_monthly) {
      res.status(400).json({ error: { code: "INVALID_PLAN", message: "Plan not found or not billable" } });
      return;
    }

    const session = await stripe.checkout.sessions.create({
      mode: "subscription",
      customer_email: user.email,
      metadata: { user_id: user.id, plan_id },
      line_items: [{ price: plan.stripe_price_monthly, quantity: 1 }],
      subscription_data: {
        trial_period_days: 14,
        metadata: { user_id: user.id, plan_id },
      },
      success_url: `${process.env.NEXT_PUBLIC_APP_URL}/billing?success=true&plan=${plan_id}`,
      cancel_url: `${process.env.NEXT_PUBLIC_APP_URL}/billing?canceled=true`,
    });

    res.json({ checkout_url: session.url });
  } catch (err) {
    next(err);
  }
});

billingRouter.post("/portal", requireAuth, async (req, res, next) => {
  try {
    const user = (req as any).user;
    const supabase = createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    );

    const { data: sub } = await supabase
      .from("subscriptions")
      .select("stripe_customer_id")
      .eq("user_id", user.id)
      .single();

    if (!sub?.stripe_customer_id) {
      res.status(404).json({ error: { code: "NO_SUBSCRIPTION", message: "No active subscription found" } });
      return;
    }

    const session = await stripe.billingPortal.sessions.create({
      customer: sub.stripe_customer_id,
      return_url: `${process.env.NEXT_PUBLIC_APP_URL}/billing`,
    });

    res.json({ portal_url: session.url });
  } catch (err) {
    next(err);
  }
});

billingRouter.post("/webhook", express.raw({ type: "application/json" }), async (req, res) => {
  const sig = req.headers["stripe-signature"] as string;
  let event: Stripe.Event;

  try {
    event = stripe.webhooks.constructEvent(req.body, sig, process.env.STRIPE_WEBHOOK_SECRET!);
  } catch (err) {
    res.status(400).send("Webhook signature verification failed");
    return;
  }

  const supabase = createClient(
    process.env.SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!
  );

  switch (event.type) {
    case "checkout.session.completed": {
      const session = event.data.object as Stripe.Checkout.Session;
      const { user_id, plan_id } = session.metadata ?? {};
      if (user_id && plan_id) {
        await supabase.from("subscriptions").upsert({
          user_id,
          plan_id,
          stripe_customer_id: session.customer as string,
          stripe_subscription_id: session.subscription as string,
          status: "active",
        });
        await supabase.from("users").update({ plan: plan_id }).eq("id", user_id);
      }
      break;
    }
    case "customer.subscription.deleted": {
      const sub = event.data.object as Stripe.Subscription;
      const userId = sub.metadata?.user_id;
      if (userId) {
        await supabase.from("subscriptions").update({ status: "canceled" }).eq("stripe_subscription_id", sub.id);
        await supabase.from("users").update({ plan: "free" }).eq("id", userId);
      }
      break;
    }
  }

  res.json({ received: true });
});

import express from "express";

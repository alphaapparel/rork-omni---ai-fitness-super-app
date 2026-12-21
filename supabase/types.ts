/* eslint-disable */
// AUTO-GENERATED — DO NOT EDIT
// Run migrations to regenerate.

export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.2"
  }
  public: {
    Tables: {
      challenges: {
        Row: {
          ends_on: string
          entries: NonNullable<Json>
          id: string
          metric: string
          title: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          ends_on: string
          entries?: NonNullable<Json>
          id: string
          metric: string
          title: string
          user_id?: string
        }
        Update: {
          ends_on?: string
          entries?: NonNullable<Json>
          id?: string
          metric?: string
          title?: string
          user_id?: string
        }
        Relationships: []
      }
      check_ins: {
        Row: {
          id: string
          photo_paths: string[]
          read: Json | null
          taken_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          id: string
          photo_paths?: string[]
          read?: Json | null
          taken_at: string
          user_id?: string
        }
        Update: {
          id?: string
          photo_paths?: string[]
          read?: Json | null
          taken_at?: string
          user_id?: string
        }
        Relationships: []
      }
      date_goals: {
        Row: {
          emoji: string
          goal_date: string
          id: string
          name: string
          target_kg: number
          user_id: string
        }
        ComputedFields: never
        Insert: {
          emoji?: string
          goal_date: string
          id: string
          name: string
          target_kg: number
          user_id?: string
        }
        Update: {
          emoji?: string
          goal_date?: string
          id?: string
          name?: string
          target_kg?: number
          user_id?: string
        }
        Relationships: []
      }
      feed_items: {
        Row: {
          friend: NonNullable<Json>
          id: string
          kind: string
          occurred_at: string
          plus_oned_by_me: boolean
          plus_ones: number
          title: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          friend: NonNullable<Json>
          id: string
          kind: string
          occurred_at?: string
          plus_oned_by_me?: boolean
          plus_ones?: number
          title: string
          user_id?: string
        }
        Update: {
          friend?: NonNullable<Json>
          id?: string
          kind?: string
          occurred_at?: string
          plus_oned_by_me?: boolean
          plus_ones?: number
          title?: string
          user_id?: string
        }
        Relationships: []
      }
      friends: {
        Row: {
          hue: number
          id: string
          name: string
          user_id: string
          username: string
        }
        ComputedFields: never
        Insert: {
          hue?: number
          id: string
          name: string
          user_id?: string
          username: string
        }
        Update: {
          hue?: number
          id?: string
          name?: string
          user_id?: string
          username?: string
        }
        Relationships: []
      }
      habit_logs: {
        Row: {
          day: string
          habit_id: string
          id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          day: string
          habit_id: string
          id: string
          user_id?: string
        }
        Update: {
          day?: string
          habit_id?: string
          id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "habit_logs_habit_id_fkey"
            columns: ["habit_id"]
            isOneToOne: false
            referencedRelation: "habits"
            referencedColumns: ["id"]
          },
        ]
      }
      habits: {
        Row: {
          amount: string | null
          cadence: string
          created_at: string
          emoji: string
          id: string
          is_recovery: boolean
          name: string
          user_id: string
          weekly_times: number | null
        }
        ComputedFields: never
        Insert: {
          amount?: string | null
          cadence?: string
          created_at?: string
          emoji?: string
          id: string
          is_recovery?: boolean
          name: string
          user_id?: string
          weekly_times?: number | null
        }
        Update: {
          amount?: string | null
          cadence?: string
          created_at?: string
          emoji?: string
          id?: string
          is_recovery?: boolean
          name?: string
          user_id?: string
          weekly_times?: number | null
        }
        Relationships: []
      }
      lift_goals: {
        Row: {
          goal_date: string
          id: string
          lift: string
          target_kg: number
          user_id: string
        }
        ComputedFields: never
        Insert: {
          goal_date: string
          id: string
          lift: string
          target_kg: number
          user_id?: string
        }
        Update: {
          goal_date?: string
          id?: string
          lift?: string
          target_kg?: number
          user_id?: string
        }
        Relationships: []
      }
      privacy_settings: {
        Row: {
          activity: string
          share_goal_weight: boolean
          user_id: string
        }
        ComputedFields: never
        Insert: {
          activity?: string
          share_goal_weight?: boolean
          user_id?: string
        }
        Update: {
          activity?: string
          share_goal_weight?: boolean
          user_id?: string
        }
        Relationships: []
      }
      runs: {
        Row: {
          distance_m: number | null
          duration_seconds: number
          id: string
          miles: number
          ran_at: string
          route: Json | null
          series: Json | null
          source: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          distance_m?: number | null
          duration_seconds: number
          id: string
          miles: number
          ran_at: string
          route?: Json | null
          series?: Json | null
          source?: string | null
          user_id?: string
        }
        Update: {
          distance_m?: number | null
          duration_seconds?: number
          id?: string
          miles?: number
          ran_at?: string
          route?: Json | null
          series?: Json | null
          source?: string | null
          user_id?: string
        }
        Relationships: []
      }
      score_days: {
        Row: {
          day: string
          parts: NonNullable<Json>
          total: number
          user_id: string
        }
        ComputedFields: never
        Insert: {
          day: string
          parts: NonNullable<Json>
          total: number
          user_id?: string
        }
        Update: {
          day?: string
          parts?: NonNullable<Json>
          total?: number
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      delete_my_data: { Args: Record<PropertyKey, never>; Returns: undefined }
      user_id: { Args: Record<PropertyKey, never>; Returns: string }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const

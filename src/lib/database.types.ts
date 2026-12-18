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
    PostgrestVersion: "17.1"
  }
  public: {
    Tables: {
      conversations: {
        Row: {
          created_at: string
          customer_id: string
          id: string
          last_message_at: string | null
          provider_user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          customer_id: string
          id?: string
          last_message_at?: string | null
          provider_user_id: string
        }
        Update: {
          created_at?: string
          customer_id?: string
          id?: string
          last_message_at?: string | null
          provider_user_id?: string
        }
        Relationships: []
      }
      customer_identity_documents: {
        Row: {
          created_at: string
          document_number: string
          document_path: string
          document_type: string
          updated_at: string
          user_id: string
          verified_at: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          document_number: string
          document_path: string
          document_type: string
          updated_at?: string
          user_id: string
          verified_at?: string | null
        }
        Update: {
          created_at?: string
          document_number?: string
          document_path?: string
          document_type?: string
          updated_at?: string
          user_id?: string
          verified_at?: string | null
        }
        Relationships: []
      }
      messages: {
        Row: {
          body: string
          conversation_id: string
          created_at: string
          id: string
          sender_id: string
        }
        ComputedFields: never
        Insert: {
          body: string
          conversation_id: string
          created_at?: string
          id?: string
          sender_id: string
        }
        Update: {
          body?: string
          conversation_id?: string
          created_at?: string
          id?: string
          sender_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "messages_conversation_id_fkey"
            columns: ["conversation_id"]
            isOneToOne: false
            referencedRelation: "conversations"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          city: string | null
          country: string | null
          created_at: string
          email: string | null
          full_name: string
          hubspot_contact_id: string | null
          hubspot_sync_error: string | null
          hubspot_sync_status: string
          hubspot_synced_at: string | null
          id: string
          phone: string | null
          role: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          city?: string | null
          country?: string | null
          created_at?: string
          email?: string | null
          full_name?: string
          hubspot_contact_id?: string | null
          hubspot_sync_error?: string | null
          hubspot_sync_status?: string
          hubspot_synced_at?: string | null
          id: string
          phone?: string | null
          role?: string
          updated_at?: string
        }
        Update: {
          city?: string | null
          country?: string | null
          created_at?: string
          email?: string | null
          full_name?: string
          hubspot_contact_id?: string | null
          hubspot_sync_error?: string | null
          hubspot_sync_status?: string
          hubspot_synced_at?: string | null
          id?: string
          phone?: string | null
          role?: string
          updated_at?: string
        }
        Relationships: []
      }
      provider_applications: {
        Row: {
          accepted_terms: boolean
          address: string
          availability: string[]
          city: string | null
          country: string | null
          created_at: string
          documents: NonNullable<Json>
          email: string
          experience_years: string
          full_name: string
          hubspot_contact_id: string | null
          hubspot_sync_error: string | null
          hubspot_sync_status: string | null
          hubspot_synced_at: string | null
          id: string
          id_document_path: string | null
          id_number: string
          phone: string
          postal_code: string
          service: string
          status: string
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          accepted_terms?: boolean
          address: string
          availability?: string[]
          city?: string | null
          country?: string | null
          created_at?: string
          documents?: NonNullable<Json>
          email: string
          experience_years: string
          full_name: string
          hubspot_contact_id?: string | null
          hubspot_sync_error?: string | null
          hubspot_sync_status?: string | null
          hubspot_synced_at?: string | null
          id?: string
          id_document_path?: string | null
          id_number: string
          phone: string
          postal_code: string
          service: string
          status?: string
          user_id?: string | null
        }
        Update: {
          accepted_terms?: boolean
          address?: string
          availability?: string[]
          city?: string | null
          country?: string | null
          created_at?: string
          documents?: NonNullable<Json>
          email?: string
          experience_years?: string
          full_name?: string
          hubspot_contact_id?: string | null
          hubspot_sync_error?: string | null
          hubspot_sync_status?: string | null
          hubspot_synced_at?: string | null
          id?: string
          id_document_path?: string | null
          id_number?: string
          phone?: string
          postal_code?: string
          service?: string
          status?: string
          user_id?: string | null
        }
        Relationships: []
      }
      provider_availability: {
        Row: {
          created_at: string
          end_time: string
          id: string
          provider_user_id: string
          start_time: string
          weekday: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          end_time: string
          id?: string
          provider_user_id: string
          start_time: string
          weekday: number
        }
        Update: {
          created_at?: string
          end_time?: string
          id?: string
          provider_user_id?: string
          start_time?: string
          weekday?: number
        }
        Relationships: []
      }
      provider_credentials: {
        Row: {
          created_at: string | null
          file_path: string | null
          id: string
          kind: string
          notes: string | null
          title: string
          user_id: string
          verified: boolean
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          file_path?: string | null
          id?: string
          kind: string
          notes?: string | null
          title: string
          user_id: string
          verified?: boolean
        }
        Update: {
          created_at?: string | null
          file_path?: string | null
          id?: string
          kind?: string
          notes?: string | null
          title?: string
          user_id?: string
          verified?: boolean
        }
        Relationships: []
      }
      provider_listings: {
        Row: {
          application_id: string
          availability: string[]
          city: string | null
          country: string | null
          display_name: string
          experience_years: string | null
          is_published: boolean
          published_at: string
          service: string
          updated_at: string
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          application_id: string
          availability?: string[]
          city?: string | null
          country?: string | null
          display_name: string
          experience_years?: string | null
          is_published?: boolean
          published_at?: string
          service: string
          updated_at?: string
          user_id?: string | null
        }
        Update: {
          application_id?: string
          availability?: string[]
          city?: string | null
          country?: string | null
          display_name?: string
          experience_years?: string | null
          is_published?: boolean
          published_at?: string
          service?: string
          updated_at?: string
          user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "provider_listings_application_id_fkey"
            columns: ["application_id"]
            isOneToOne: true
            referencedRelation: "provider_applications"
            referencedColumns: ["id"]
          },
        ]
      }
      provider_services: {
        Row: {
          created_at: string | null
          currency: string
          description: string | null
          id: string
          is_active: boolean
          price: number
          provider_user_id: string
          service_id: string
          updated_at: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          currency?: string
          description?: string | null
          id?: string
          is_active?: boolean
          price: number
          provider_user_id: string
          service_id: string
          updated_at?: string | null
        }
        Update: {
          created_at?: string | null
          currency?: string
          description?: string | null
          id?: string
          is_active?: boolean
          price?: number
          provider_user_id?: string
          service_id?: string
          updated_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "provider_services_service_id_fkey"
            columns: ["service_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id"]
          },
        ]
      }
      provider_settings: {
        Row: {
          billing_model: string
          cancellation_window_hours: number
          created_at: string | null
          customer_cancellation_penalty_pct: number
          provider_cancellation_penalty_pct: number
          updated_at: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          billing_model?: string
          cancellation_window_hours?: number
          created_at?: string | null
          customer_cancellation_penalty_pct?: number
          provider_cancellation_penalty_pct?: number
          updated_at?: string | null
          user_id: string
        }
        Update: {
          billing_model?: string
          cancellation_window_hours?: number
          created_at?: string | null
          customer_cancellation_penalty_pct?: number
          provider_cancellation_penalty_pct?: number
          updated_at?: string | null
          user_id?: string
        }
        Relationships: []
      }
      reviews: {
        Row: {
          comment: string | null
          created_at: string
          customer_id: string
          id: string
          provider_user_id: string
          punctuality: number | null
          rating: number
          request_id: string
          treatment: number | null
        }
        ComputedFields: never
        Insert: {
          comment?: string | null
          created_at?: string
          customer_id: string
          id?: string
          provider_user_id: string
          punctuality?: number | null
          rating: number
          request_id: string
          treatment?: number | null
        }
        Update: {
          comment?: string | null
          created_at?: string
          customer_id?: string
          id?: string
          provider_user_id?: string
          punctuality?: number | null
          rating?: number
          request_id?: string
          treatment?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "reviews_request_id_fkey"
            columns: ["request_id"]
            isOneToOne: true
            referencedRelation: "service_requests"
            referencedColumns: ["id"]
          },
        ]
      }
      service_categories: {
        Row: {
          id: string
          is_active: boolean
          name: string
          slug: string
          sort_order: number
        }
        ComputedFields: never
        Insert: {
          id?: string
          is_active?: boolean
          name: string
          slug: string
          sort_order?: number
        }
        Update: {
          id?: string
          is_active?: boolean
          name?: string
          slug?: string
          sort_order?: number
        }
        Relationships: []
      }
      service_requests: {
        Row: {
          address: string | null
          cancellation_window_hours: number
          cancelled_at: string | null
          cancelled_by: string | null
          city: string | null
          completed_at: string | null
          country: string | null
          created_at: string
          currency: string
          customer_id: string
          customer_penalty_pct: number
          description: string
          id: string
          penalty_pct_applied: number | null
          price: number
          provider_penalty_pct: number
          provider_user_id: string
          scheduled_at: string
          service_id: string
          service_name: string
          status: string
          time_slot: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          address?: string | null
          cancellation_window_hours: number
          cancelled_at?: string | null
          cancelled_by?: string | null
          city?: string | null
          completed_at?: string | null
          country?: string | null
          created_at?: string
          currency: string
          customer_id: string
          customer_penalty_pct: number
          description: string
          id?: string
          penalty_pct_applied?: number | null
          price: number
          provider_penalty_pct: number
          provider_user_id: string
          scheduled_at: string
          service_id: string
          service_name: string
          status?: string
          time_slot: string
          updated_at?: string
        }
        Update: {
          address?: string | null
          cancellation_window_hours?: number
          cancelled_at?: string | null
          cancelled_by?: string | null
          city?: string | null
          completed_at?: string | null
          country?: string | null
          created_at?: string
          currency?: string
          customer_id?: string
          customer_penalty_pct?: number
          description?: string
          id?: string
          penalty_pct_applied?: number | null
          price?: number
          provider_penalty_pct?: number
          provider_user_id?: string
          scheduled_at?: string
          service_id?: string
          service_name?: string
          status?: string
          time_slot?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "service_requests_service_id_fkey"
            columns: ["service_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id"]
          },
        ]
      }
      services: {
        Row: {
          allows_custom_description: boolean
          category_id: string
          id: string
          is_active: boolean
          name: string
          price_unit: string
          requires_certification: boolean
          slug: string
          sort_order: number | null
          subgroup: string | null
        }
        ComputedFields: never
        Insert: {
          allows_custom_description?: boolean
          category_id: string
          id?: string
          is_active?: boolean
          name: string
          price_unit?: string
          requires_certification?: boolean
          slug: string
          sort_order?: number | null
          subgroup?: string | null
        }
        Update: {
          allows_custom_description?: boolean
          category_id?: string
          id?: string
          is_active?: boolean
          name?: string
          price_unit?: string
          requires_certification?: boolean
          slug?: string
          sort_order?: number | null
          subgroup?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "services_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "service_categories"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      provider_rating_summary: {
        Row: {
          avg_punctuality: number | null
          avg_rating: number | null
          avg_treatment: number | null
          provider_user_id: string | null
          review_count: number | null
        }
        ComputedFields: never
        Relationships: []
      }
    }
    Functions: {
      admin_list_provider_applications: {
        Args: Record<PropertyKey, never>
        Returns: {
          id: string
          created_at: string
          full_name: string
          email: string
          phone: string
          service: string
          experience_years: string
          city: string | null
          country: string | null
          id_number: string
          id_document_path: string | null
          status: string
          has_account: boolean
        }[]
      }
      admin_review_provider_application: {
        Args: { p_id: string; p_status: string }
        Returns: string
      }
      cancel_service_request: {
        Args: { p_request_id: string }
        Returns: number
      }
      complete_service_request: {
        Args: { p_request_id: string }
        Returns: undefined
      }
      get_counterpart_names: {
        Args: { p_user_ids: string[] }
        Returns: { display_name: string; user_id: string }[]
      }
      report_provider_no_show: {
        Args: { p_request_id: string }
        Returns: number
      }
      respond_to_service_request: {
        Args: { p_accept: boolean; p_request_id: string }
        Returns: string
      }
      verify_aah_provider_webhook_secret: {
        Args: { candidate_secret: string }
        Returns: boolean
      }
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


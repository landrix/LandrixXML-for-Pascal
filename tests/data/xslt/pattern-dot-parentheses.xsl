<?xml version="1.0" encoding="UTF-8"?>
<!-- patterns that begin with "." in parentheses and are allowed: a path
     in or after the parentheses -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:mode name="p" on-no-match="shallow-skip"/>
  <xsl:mode name="q" on-no-match="shallow-skip"/>
  <xsl:template match="/">
    <out><xsl:apply-templates select="*" mode="p"/><xsl:apply-templates select="*" mode="q"/></out>
  </xsl:template>
  <xsl:template match="(./a)" mode="p">[./a <xsl:value-of select="."/>]</xsl:template>
  <xsl:template match="(.)/b" mode="q">[/b <xsl:value-of select="."/>]</xsl:template>
</xsl:stylesheet>

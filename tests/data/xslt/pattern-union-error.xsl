<?xml version="1.0" encoding="UTF-8"?>
<!-- a dynamic error in one branch of a union pattern does not keep the
     node from matching a later branch, also inside a path -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:variable name="d"><r><a v="x" w="1"/><a v="1"/><b v="x" w="1"/></r></xsl:variable>
  <xsl:template match="/"><out><xsl:apply-templates select="$d/r/*"/></out></xsl:template>
  <xsl:template match="r/(a[xs:integer(@v) = 1] | a[@w])"><hit v="{@v}"/></xsl:template>
  <xsl:template match="b[xs:integer(@v) = 1] | b[@w]"><hit v="{@v}"/></xsl:template>
  <xsl:template match="a | b" priority="-9"><miss v="{@v}"/></xsl:template>
</xsl:stylesheet>

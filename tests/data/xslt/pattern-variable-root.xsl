<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 5.5.2: a pattern that starts with a variable reference
     matches the nodes of the variable, also in a tree without document
     node (an element made by a variable with as). -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="base" as="element()"><base><c>1</c><c>2</c></base></xsl:variable>
  <xsl:variable name="doc"><d><c>3</c></d></xsl:variable>
  <xsl:template match="/"><out><xsl:apply-templates select="$base, $base/c, $doc/d/c"/></out></xsl:template>
  <xsl:template match="$base">[base]</xsl:template>
  <xsl:template match="$base/c">[c <xsl:value-of select="."/>]</xsl:template>
  <xsl:template match="$doc//c">[doc c <xsl:value-of select="."/>]</xsl:template>
</xsl:stylesheet>

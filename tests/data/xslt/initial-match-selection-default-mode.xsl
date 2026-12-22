<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.3: a match selection without an initial mode goes to the
     default mode (default-mode of the principal module); the global
     variables see the source document. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" default-mode="d">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="count" select="count(//item)"/>
  <xsl:template match="item" mode="d"><d n="{@n}" of="{$count}"/></xsl:template>
</xsl:stylesheet>

<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.3: an initial match selection instead of the source's
     document node (evaluated with the document node as the context item):
     the templates of the initial mode applied to each item, in order;
     position() and last() count the selection. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:template match="/"><wrong/></xsl:template>
  <xsl:template match="item" mode="m">
    <xsl:param name="p" select="'none'"/>
    <i n="{@n}" pos="{position()}" last="{last()}" p="{$p}" root="{name(/*)}"/>
  </xsl:template>
</xsl:stylesheet>

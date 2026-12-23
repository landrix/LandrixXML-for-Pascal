<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:result-document inside attributes, comments, processing
     instructions, value-of, namespaces, messages, document nodes and
     attribute sets: no temporary output state in XSLT 3.0 (25.2); the
     documents go to secondary files the case does not compare -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:attribute-set name="s">
    <xsl:attribute name="set">s<xsl:result-document href="nested-set.xml"><s/></xsl:result-document></xsl:attribute>
  </xsl:attribute-set>
  <xsl:template match="/">
    <out>
      <a xsl:use-attribute-sets="s"><xsl:attribute name="x">1<xsl:result-document href="nested-a.xml"><a/></xsl:result-document></xsl:attribute></a>
      <xsl:comment>c<xsl:result-document href="nested-c.xml"><c/></xsl:result-document></xsl:comment>
      <xsl:processing-instruction name="p">p<xsl:result-document href="nested-p.xml"><p/></xsl:result-document></xsl:processing-instruction>
      <v><xsl:value-of>v<xsl:result-document href="nested-v.xml"><v/></xsl:result-document></xsl:value-of></v>
      <n><xsl:namespace name="n">urn:n<xsl:result-document href="nested-n.xml"><n/></xsl:result-document></xsl:namespace></n>
      <xsl:message>m<xsl:result-document href="nested-m.xml"><m/></xsl:result-document></xsl:message>
      <xsl:document>d<xsl:result-document href="nested-d.xml"><d/></xsl:result-document></xsl:document>
    </out>
  </xsl:template>
</xsl:stylesheet>

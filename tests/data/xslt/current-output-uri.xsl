<?xml version="1.0" encoding="UTF-8"?>
<!-- current-output-uri() (XSLT 3.0 25.3.1): the base output URI or the
     URI of the xsl:result-document being evaluated; absent in stylesheet
     functions, inline functions, dynamic calls (a named function
     reference), global variables and parameters and patterns, present in
     a temporary tree (xsl:document); r1 is written to secondary.xml, which the
     case does not compare -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <xsl:variable name="gs" select="exists(current-output-uri())"/>
  <xsl:variable name="gc"><xsl:sequence select="exists(current-output-uri())"/></xsl:variable>
  <xsl:param name="ps" select="exists(current-output-uri())"/>
  <xsl:key name="k" match="*[exists(current-output-uri())]" use="exists(current-output-uri())"/>
  <xsl:function name="f:f"><xsl:sequence select="exists(current-output-uri())"/></xsl:function>
  <xsl:function name="f:apply"><xsl:apply-templates select="$doc" mode="m"/></xsl:function>
  <xsl:variable name="doc" select="/doc"/>
  <xsl:template name="t"><xsl:sequence select="exists(current-output-uri())"/></xsl:template>
  <xsl:template match="doc" mode="m"><xsl:sequence select="exists(current-output-uri())"/></xsl:template>
  <xsl:template match="doc[exists(current-output-uri())]" mode="p" priority="2">pattern-true</xsl:template>
  <xsl:template match="doc" mode="p">pattern-false</xsl:template>
  <xsl:template match="/">
    <out>
      <top v="{ends-with(current-output-uri(), '/current-output-uri.out')}"/>
      <gs v="{$gs}"/><gc v="{$gc}"/><ps v="{$ps}"/>
      <lv><xsl:variable name="l"><xsl:sequence select="exists(current-output-uri())"/></xsl:variable><xsl:value-of select="$l"/></lv>
      <ls><xsl:variable name="l2" select="exists(current-output-uri())"/><xsl:value-of select="$l2"/></ls>
      <fn v="{f:f()}"/>
      <dyn v="{let $g := f:f#0 return $g()}"/>
      <inl v="{(function() { exists(current-output-uri()) })()}"/>
      <ref v="{let $c := current-output-uri#0 return exists($c())}"/>
      <ct><xsl:call-template name="t"/></ct>
      <at><xsl:apply-templates select="doc" mode="m"/></at>
      <fa><xsl:sequence select="f:apply()"/></fa>
      <pt><xsl:apply-templates select="doc" mode="p"/></pt>
      <key v="{count(key('k', true()))} {count(key('k', false()))}"/>
      <ty v="{current-output-uri() instance of xs:anyURI}"/>
      <td><xsl:document><xsl:sequence select="exists(current-output-uri())"/></xsl:document></td>
      <xsl:result-document href="secondary.xml"><r1 v="{ends-with(current-output-uri(), '/secondary.xml')}"/></xsl:result-document>
      <after v="{ends-with(current-output-uri(), '/current-output-uri.out')}"/>
      <xsl:for-each select="1 to 2">
        <xsl:sort select="exists(current-output-uri())"/>
        <s v="{.}"/>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>

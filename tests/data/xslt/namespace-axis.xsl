<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <!-- the namespace axis in expressions: values, variables, sorting,
       grouping, functions, generate-id(), predicates of a pattern -->
  <xsl:output indent="yes"/>
  <xsl:key name="elements" match="*" use="name()"/>
  <xsl:variable name="all" select="//namespace::*"/>
  <xsl:function name="f:made" as="node()*">
    <!-- nodes of a temporary tree the function leaves -->
    <xsl:variable name="t"><a xmlns:t="urn:t"/></xsl:variable>
    <xsl:sequence select="$t/a/namespace::t"/>
  </xsl:function>
  <xsl:function name="f:uri" as="xs:string">
    <xsl:param name="n" as="namespace-node()"/>
    <xsl:sequence select="$n"/>
  </xsl:function>
  <xsl:template match="/">
    <out count="{count($all)}">
      <xsl:for-each select="//*">
        <e name="{name()}" id="{generate-id()}">
          <xsl:for-each select="namespace::*">
            <n name="{name()}" position="{position()}" id="{generate-id()}" same="{. is $all[generate-id() = current()/generate-id()]}">
              <xsl:value-of select="."/>
            </n>
          </xsl:for-each>
          <v><xsl:value-of select="namespace::*" separator="|"/></v>
          <xsl:apply-templates select="."/>
        </e>
      </xsl:for-each>
      <xsl:for-each select="$all">
        <xsl:sort select="string()" order="descending"/>
        <xsl:sort select="name(..)"/>
        <s><xsl:value-of select="name(..), name(), ." separator=" "/></s>
      </xsl:for-each>
      <xsl:for-each-group select="$all" group-by="string()">
        <g uri="{current-grouping-key()}"><xsl:value-of select="current-group()/name(..)"/></g>
      </xsl:for-each-group>
      <keys>
        <xsl:for-each select="//namespace::*[name() = 'xml']">
          <xsl:value-of select="count(key('elements', name(..))), ''"/>
        </xsl:for-each>
      </keys>
      <xsl:for-each select="1 to 2">
        <f><xsl:value-of select="f:made() ! (name(), string(), name(..)), f:uri(f:made())"/></f>
      </xsl:for-each>
      <d><xsl:value-of select="f:made() is f:made()"/></d>
    </out>
  </xsl:template>
  <xsl:template match="*[namespace::b = 'urn:b2']" priority="1"><b/></xsl:template>
  <xsl:template match="*"/>
</xsl:stylesheet>

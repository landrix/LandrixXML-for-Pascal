<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- keys on namespace nodes, key() with one as its context, value and
       third argument -->
  <xsl:output indent="yes"/>
  <xsl:key name="ns" match="namespace::*" use="name()"/>
  <xsl:key name="both" match="namespace::* | *" use="string()"/>
  <xsl:key name="element" match="*" use="name()"/>
  <xsl:key name="value" match="*" use="namespace::*"/>
  <xsl:key name="dot" match="." use="'x'"/>
  <xsl:key name="self" match="self::namespace-node()" use="'x'"/>
  <xsl:key name="except" match="namespace::* except namespace::xml" use="'x'"/>
  <xsl:key name="second" match="namespace::*[2]" use="'x'"/>
  <xsl:key name="z" match="namespace::z" use="."/>
  <xsl:key name="chain" match="key('ns', 'p')" use="name(..)"/>
  <xsl:template match="/">
    <xsl:variable name="t"><e xmlns:z="urn:z"><g><h xmlns:z="urn:z2"/></g></e></xsl:variable>
    <out>
      <ns><xsl:value-of select="key('ns', 'p')/name(..), key('ns', 'q') is /*/*[1]/namespace::q, count(key('ns', '')),
        key('ns', ('p', 'q', 'xml'))/concat(name(..), ':', name())"/></ns>
      <top><xsl:value-of select="count(key('both', 'urn:p', /*/*[1])), count(key('both', 'urn:p', /*)),
        key('both', 'urn:p', /*/*[1]/namespace::p) ! name(..), '|', key('both', 'urn:p', /*/*[1]/namespace::q) ! name(..)"/></top>
      <context><xsl:value-of select="count(key('element', 'a', /*/namespace::p)), /*/namespace::p/count(key('element', 'a'))"/></context>
      <value><xsl:value-of select="key('value', 'urn:q')/name(), '|', key('value', /*/*[1]/namespace::q)/name(), '|',
        key('value', /*/namespace::*)/name()"/></value>
      <dot><xsl:value-of select="count(key('dot', 'x')), key('dot', 'x')/name()"/></dot>
      <self><xsl:value-of select="count(key('self', 'x')), key('self', 'x')/name()"/></self>
      <except><xsl:value-of select="count(key('except', 'x')), key('except', 'x')/name()"/></except>
      <second><xsl:value-of select="count(key('second', 'x')), key('second', 'x')/name()"/></second>
      <chain><xsl:value-of select="key('chain', ('b', 'c'))/concat(name(..), ':', name())"/></chain>
      <tree><xsl:value-of select="key('z', 'urn:z', $t)/name(..), key('z', 'urn:z2', $t)/name(..), key('z', 'urn:z', $t//g)/name(..)"/></tree>
    </out>
  </xsl:template>
</xsl:stylesheet>
